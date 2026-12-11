#!/usr/bin/env python3
"""Audit four unresolved scenery bytes without assigning invented meanings.

The exact loaded image and every decoded source instruction are checked.
Explicit effective addresses are decoded from opcodes, independently of source
labels. The result distinguishes direct references, bounded water-array views,
known generic-read envelopes and remaining computed-address uncertainty.
Without --check only this topic's JSON manifest is regenerated.
"""
from __future__ import annotations

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re

PROJECT=Path(__file__).resolve().parents[1]
ORIGIN=0x600
SIZE=362496
SHA256='009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d'
OUTPUT=PROJECT/'docs/unresolved-scenery-state.json'
TARGETS=(0x1885A,0x1885B,0x1885C,0x1885D)
WINDOW=(0x18848,0x1894C)
CENSUS_SHA256='99b76185b1a17339b0ced28fee1ec5f2a588e31b90c635fa3f568aaeb4970b2e'
BLOCKS=(
    ('reset',0x18958,0x18A04,'d0d6c91b093e53806162f8ef6dd29c325f5788f69e2f19444216c3dcaca59723'),
    ('water_initialization',0x18A1E,0x18A60,'5fc16e391669f4e0a5df23bb04bea4c1c132bc8ede1b3e1fd41990557979a4c4'),
    ('water_phase',0x18C7E,0x18CE2,'b4e6366cb493d3047fe4cfbd6a18da51a12a0b6cfd558b0248c571ab793ab586'),
    ('reflection',0x18CE2,0x18D56,'d50109c1d36c4c17e3064253fa85b22a010d0acb0e4cea703f56f5723851c8bb'),
    ('shoreline',0x18DC2,0x18E04,'99ff9ec849c926dbbce49c1246e3d105447d2635b372a5a8651e58dd480ce267'),
    ('foam',0x18F44,0x19190,'fdf7f9548a420277d42e53b20389f2fb9fde4ddaa4c8e4613a8035a127ea34a0'),
    ('drift',0x191A0,0x191F4,'7f7782af64ac8c5ce210b36d9cd01daf2e57d45c22ff9c962996557ebd1a7970'),
    ('basic_selection',0x19214,0x19366,'46779c0f8bc03fed29dee746c6bd89bfec6d4aaedab1854ebfc9bfcbfeb27d47'),
    ('live_random',0x0785C,0x078BA,'f6f57ea141397d285ed506965b28b992a675f2dbd07a4b3c6aee113bec1eddb3'),
    ('residual_random',0x02E9C,0x02EDC,'376c10c6393860287efa93a74cde511a01c3db1a3dad7c7ad6b8d8acb9538452'),
)
INSTRUCTION=re.compile(
    r'^\s+(?!(?:DC|DS)\.[BWL](?:\s|$))'
    r'([A-Za-z][A-Za-z0-9]*(?:\.[A-Za-z])?)\s*([^;]*?)'
    r'\s*;([0-9A-Fa-f]{5,6}):\s*([0-9A-Fa-f]+)\s*$')


def require(condition,message):
    if not condition:raise ValueError(message)


def sha(data):return hashlib.sha256(data).hexdigest()
def s16(value):return value-65536 if value&0x8000 else value


def source_rows(text,image):
    rows={}
    for line in text.splitlines():
        match=INSTRUCTION.fullmatch(line)
        if not match:continue
        mnemonic,_,address,encoded=match.groups();address=int(address,16)
        raw=bytes.fromhex(encoded)
        require(address not in rows and address%2==0 and len(raw)%2==0,'Invalid instruction boundary')
        require(ORIGIN<=address<address+len(raw)<=ORIGIN+len(image),'Instruction outside image')
        require(raw==image[address-ORIGIN:address-ORIGIN+len(raw)],f'Instruction bytes differ at ${address:05X}')
        rows[address]={'address':address,'mnemonic':mnemonic.upper(),'bytes':raw.hex()}
    end=ORIGIN
    for address,row in sorted(rows.items()):
        require(address>=end,'Overlapping instruction rows');end=address+len(row['bytes'])//2
    return rows


def explicit_operands(row):
    """Decode this listing's explicit 68000 EAs; do not infer register values.

    An absolute/PC-displacement EA has a fixed address. A register-relative,
    indexed or post/preincrement EA remains unresolved here. Instruction fetch,
    exception/return stack traffic and chipset DMA are outside this inventory.
    """
    pc=row['address'];raw=bytes.fromhex(row['bytes']);op=int.from_bytes(raw[:2],'big')
    mnemonic=row['mnemonic'];base=mnemonic.split('.')[0]
    width={'B':1,'W':2,'L':4}.get(mnemonic.split('.')[-1])
    operands=[];offset=2

    def ea(mode,register,position,size,access):
        item={'access':access,'width':size,'mode':mode,'register':register}
        length=0
        if mode in (0,1):item['kind']='register'
        elif mode in (2,3,4):item['kind']={2:'indirect',3:'postincrement',4:'predecrement'}[mode]
        elif mode in (5,6):
            length=2;require(position+length<=len(raw),'Truncated register EA')
            extension=int.from_bytes(raw[position:position+2],'big')
            item['kind']='displacement' if mode==5 else 'indexed'
            item['displacement']=s16(extension) if mode==5 else int.from_bytes(raw[position+1:position+2],'big',signed=True)
            if mode==6:item['extension']=extension
        elif mode==7:
            if register==0:
                length=2;item['kind']='absolute_short';item['effective_address']=s16(int.from_bytes(raw[position:position+2],'big'))&0xFFFFFFFF
            elif register==1:
                length=4;item['kind']='absolute_long';item['effective_address']=int.from_bytes(raw[position:position+4],'big')
            elif register==2:
                length=2;item['kind']='pc_relative';item['effective_address']=(pc+position+s16(int.from_bytes(raw[position:position+2],'big')))&0xFFFFFFFF
            elif register==3:
                length=2;item['kind']='pc_indexed';item['pc_base']=pc+position
                item['displacement']=int.from_bytes(raw[position+1:position+2],'big',signed=True)
                item['extension']=int.from_bytes(raw[position:position+2],'big')
            elif register==4:
                require(size in (1,2,4),'Immediate operand has no scalar size')
                length=4 if size==4 else 2;item['kind']='immediate'
                item['value']=int.from_bytes(raw[position:position+length],'big')&((1<<(8*size))-1)
            else:raise ValueError('Unsupported mode-seven EA')
        else:raise ValueError('Invalid EA mode')
        require(position+length<=len(raw),'Truncated EA extension')
        operands.append(item)
        return position+length

    mode,register=(op>>3)&7,op&7
    if base in {'MOVE','MOVEA'}:
        if op>>12 in (1,2,3):
            size={1:1,2:4,3:2}[op>>12]
            offset=ea(mode,register,2,size,'read')
            offset=ea((op>>6)&7,(op>>9)&7,offset,size,'write')
        elif op&0xFFC0 in {0x40C0,0x42C0,0x44C0,0x46C0}:
            offset=ea(mode,register,2,2,'write' if op&0xFFC0 in {0x40C0,0x42C0} else 'read')
        elif op&0xFFF0==0x4E60:pass
        else:raise ValueError(f'Unexpected MOVE form at ${pc:05X}')
    elif base=='MOVEM':
        count=int.from_bytes(raw[2:4],'big').bit_count();size=4 if op&0x40 else 2
        offset=ea(mode,register,4,size*count,'read' if op&0x400 else 'write')
    elif base in {'LEA','PEA','JSR','JMP'}:
        offset=ea(mode,register,2,None,'control_address' if base in {'JSR','JMP'} else 'address')
    elif base in {'ADDI','SUBI','ANDI','ORI','EORI','CMPI'}:
        require(width in (1,2,4),'Immediate arithmetic has no width')
        offset=2+(4 if width==4 else 2)
        # CCR/SR immediate forms have no ordinary EA extension or memory operand.
        if op&0x003F!=0x003C:offset=ea(mode,register,offset,width,'read' if base=='CMPI' else 'read_write')
    elif base in {'BTST','BSET','BCLR','BCHG'}:
        offset=4 if op&0x0100==0 else 2
        offset=ea(mode,register,offset,4 if mode==0 else 1,'read' if base=='BTST' else 'read_write')
    elif base in {'ADDQ','SUBQ','CLR','TST','NEG','NEGX','NOT'}:
        offset=ea(mode,register,2,width,'read' if base=='TST' else 'write' if base=='CLR' else 'read_write')
    elif base in {'ADD','SUB','AND','OR','CMP','EOR','ADDA','SUBA','CMPA'}:
        opmode=(op>>6)&7
        size=(2 if opmode==3 else 4) if base in {'ADDA','SUBA','CMPA'} else width
        access='read_write' if base=='EOR' or (base in {'ADD','SUB','AND','OR'} and opmode>=4) else 'read'
        offset=ea(mode,register,2,size,access)
    elif base in {'MULU','MULS','DIVU','DIVS','CHK'}:
        offset=ea(mode,register,2,2,'read')
    elif base in {'ROXL','ROXR','ROL','ROR','ASL','ASR','LSL','LSR'}:
        if op&0x00C0==0x00C0:offset=ea(mode,register,2,2,'read_write')
    elif base in {'ST','SF','SNE','SEQ','SCC','SCS','SGT','SGE','SLT','SLE','SPL','SMI','SHI','SLS','SVC','SVS'}:
        offset=ea(mode,register,2,1,'write')
    elif base in {'ABCD','SBCD','ADDX','SUBX','CMPM'}:
        # These forms have register/predecrement/postincrement operands only.
        # No extension can encode an absolute or PC-relative address.
        pass
    elif base.startswith('DB'):offset=4
    elif base in {'BRA','BSR','BEQ','BNE','BGE','BGT','BLE','BLT','BMI','BPL','BCC','BCS','BHI','BLS','BVC','BVS'}:
        offset=4 if raw[1]==0 else 2
    elif base in {'RTS','RTE','RTR','NOP','SWAP','MOVEQ','TRAP','EXG','EXT'}:pass
    elif base=='LINK':offset=4
    elif base=='UNLK':pass
    else:raise ValueError(f'Unreviewed instruction form {mnemonic} at ${pc:05X}')
    require(offset==len(raw),f'EA length mismatch at ${pc:05X}: {mnemonic}, {offset}/{len(raw)}')
    return operands


def build(image,source):
    require(len(image)==SIZE and sha(image)==SHA256,'Wrong reference image')
    rows=source_rows(source,image)
    canonical=''.join(f"{a:06x}:{r['mnemonic']}:{r['bytes']}\n" for a,r in sorted(rows.items())).encode()
    require(len(rows)==10020 and sum(len(r['bytes'])//2 for r in rows.values())==40378,
            'Decoded instruction census changed')
    require(sha(canonical)==CENSUS_SHA256,'Numeric instruction census changed')
    def read(address,width):
        require(ORIGIN<=address<address+width<=ORIGIN+len(image),'Read outside reference')
        return image[address-ORIGIN:address-ORIGIN+width]
    evidence={};blocks=[]
    for name,start,end,digest in BLOCKS:
        require(sha(read(start,end-start))==digest,f'{name} block bytes differ')
        cursor=start;addresses=[]
        while cursor<end:
            require(cursor in rows,f'Missing {name} instruction at ${cursor:05X}')
            row=rows[cursor];addresses.append(cursor)
            evidence[cursor]={**row,'block':name}
            cursor+=len(row['bytes'])//2
        require(cursor==end,f'{name} end is not an instruction boundary')
        blocks.append({'name':name,'start':start,'end_exclusive':end,'sha256':digest,
                       'instruction_addresses':addresses})

    decoded={address:explicit_operands(row) for address,row in rows.items()}
    fixed=[];overlapping=[];forming=[];immediate_bases=[];default_writes=[]
    for address,operands in sorted(decoded.items()):
        for index,operand in enumerate(operands):
            if 'effective_address' not in operand:continue
            target=operand['effective_address'];width=operand['width'];access=operand['access']
            if WINDOW[0]<=target<WINDOW[1]:
                fixed.append({**rows[address],'operand_index':index,**operand})
            if access in {'read','write','read_write'} and width and any(target<=byte<target+width for byte in TARGETS):
                overlapping.append({**rows[address],'operand_index':index,**operand})
            if access=='address' and WINDOW[0]<=target<0x18869:
                forming.append({**rows[address],'operand_index':index,**operand})
            if access in {'write','read_write'} and width and target<0x1936E and target+width>0x1936A:
                default_writes.append({**rows[address],'operand_index':index,**operand})
        for index,operand in enumerate(operands):
            if operand['kind']=='immediate' and operand['width']==4 and WINDOW[0]<=operand['value']<WINDOW[1]:
                immediate_bases.append({**rows[address],'operand_index':index,**operand})
    expected={(0x19328,0x1885A),(0x18986,0x1885B),(0x1898C,0x1885C),(0x192CC,0x1885D)}
    require({(x['address'],x['effective_address']) for x in overlapping}==expected,
            'Unexpected direct overlap inventory')
    require(len(overlapping)==4 and all(x['access']=='write' and x['width']==1 for x in overlapping),
            'Unexpected overlapping read or wider access')
    require(len(fixed)==236 and len({x['address'] for x in fixed})==234,'State-window census changed')
    require(not forming and not immediate_bases and not default_writes,'Unexpected address formation or table write')
    fields=[]
    raw_expected={0x1885A:0x1932A,0x1885B:0x18988,0x1885C:0x1898E,0x1885D:0x192D0}
    for target in TARGETS:
        pattern=target.to_bytes(4,'big');positions=[];offset=0
        while True:
            offset=image.find(pattern,offset)
            if offset<0:break
            positions.append(offset+ORIGIN);offset+=1
        require(positions==[raw_expected[target]],'Unexpected raw address occurrence')
        require(read(target,1)==b'\x00','Unknown field initial value changed')
        fields.append({'address':target,'loaded_value':0,'raw_32bit_address_occurrences':positions,
                       'direct_accesses':[x for x in overlapping if x['effective_address']==target],
                       'meaning':'Unresolved; no functional consumer established'})

    defaults=list(read(0x1936A,4));event_ids=list(read(0x19366,4))
    require(defaults==[0,0,0,0] and event_ids==[1,2,3,4],'Basic group tables differ')
    def group_index(word):return (word&0xFF00)|((word&255)>>3)
    paths=[]
    for name,incoming in [('normal_basic_choice',range(32)),('requested_bird',range(8)),('requested_fish',[24])]:
        indices=sorted({group_index(word) for word in incoming})
        require(all(0<=index<4 for index in indices),'Unbounded ordinary group selector')
        paths.append({'path':name,'incoming_words':list(incoming),'group_indices':indices,
                      'table_read_addresses':[0x1936A+i for i in indices],
                      'loaded_table_values':sorted({defaults[i] for i in indices})})
    raw_addresses={0x1936A+s16(group_index(word)) for word in range(65536)}
    require(len(raw_addresses)==8192 and not raw_addresses.intersection(TARGETS),
            'Unexpected raw group-index reach')
    raw_cases=[]
    for incoming in (0x0100,0x8000,0xF500):
        index=group_index(incoming);target=0x1936A+s16(index)
        raw_cases.append({'incoming_word':incoming,'shifted_word':index,'read_address':target,
                          'loaded_byte':read(target,1)[0]})
    require(raw_cases[0]['read_address']==0x1946A and raw_cases[0]['loaded_byte']==0xFC,
            'Raw-entry qualification changed')

    views=[]
    def view(name,block,base,offsets,width,access,condition):
        offsets=sorted(set(offsets));starts=[base+i for i in offsets]
        accessed={address+j for address in starts for j in range(width)}
        require(accessed and not accessed.intersection(TARGETS),f'{name} overlaps unknown bytes')
        views.append({'name':name,'evidence_block':block,'base':base,'byte_offsets':offsets,
                      'access':access,'width':width,'minimum_address':min(accessed),
                      'maximum_address':max(accessed),'distinct_bytes':len(accessed),
                      'condition':condition})
    row_offsets=list(range(21));word_offsets=list(range(0,42,2))
    condition='An uninterrupted execution of the pinned local loop with its stated entry; no external pointer mutation.'
    for base,offsets,width,name in ((0x18869,row_offsets,1,'initial row phases'),
                                   (0x18869,range(21,42),1,'initial phase steps'),
                                   (0x188E8,word_offsets,2,'initial reflection offsets'),
                                   (0x188BE,word_offsets,2,'initial foam offsets')):
        view(name,'water_initialization',base,offsets,width,'write',condition)
    for base,width,name,access in ((0x18869,1,'advance row phases','read_write'),
                                  (0x1887E,1,'phase-step reads','read'),
                                  (0x18893,1,'primary mask writes','write'),
                                  (0x188A8,1,'secondary mask writes','write'),
                                  (0x188E8,2,'reflection-offset writes','write')):
        view(name,'water_phase',base,row_offsets if width==1 else word_offsets,width,access,condition)
    view('reflection work-word reads','reflection',0x188E8,word_offsets,2,'read',condition)
    shoreline=[int.from_bytes(read(0x18D9E+2*i,2),'big') for i in range(18)]
    require(shoreline==[20,19,18,16,14,13,11,10,8,5,23,24,27,30,33,35,36,38],
            'Shoreline offsets differ')
    view('shoreline mask-byte reads','shoreline',0x18893,shoreline,1,'read',
         condition+' Uses the loaded 18-word shoreline-offset table.')
    foam_reads=[]
    for address,operands in sorted(decoded.items()):
        if not 0x18F44<=address<0x19190:continue
        for operand in operands:
            if operand['kind']=='displacement' and operand['register']==4 and operand['access']=='read':
                require(operand['width']==1,'Foam mask width changed')
                foam_reads.append({'instruction_address':address,'displacement':operand['displacement']})
    require(len(foam_reads)==16,'Foam mask-read count changed')
    view('foam mask-byte reads','foam',0x18893,[x['displacement'] for x in foam_reads],1,'read',condition)
    view('water phase drift','drift',0x18869,row_offsets,1,'read_write',condition)
    require(min(x['minimum_address'] for x in views)==0x18869,'Water lower bound changed')
    # These are effective-address envelopes, not claims about physical memory.
    envelopes=[]
    for name,block,base,displacement,sites in (
        ('live first byte read','live_random',0x785C,0,[0x788E]),
        ('live second byte read','live_random',0x785C,100,[0x7896]),
        ('residual byte reads','residual_random',0x343CA,0,[0x2EBE,0x2EC2])):
        low=base+displacement-32768;high=base+displacement+32767
        wrapped=([[0,high],[low&0xFFFFFFFF,0xFFFFFFFF]] if low<0 else [[low,high]])
        require(not any(start<=target<=end for start,end in wrapped for target in TARGETS),
                'Generic read envelope overlaps unknown bytes')
        envelopes.append({'name':name,'evidence_block':block,'read_instructions':sites,'base':base,
                          'displacement':displacement,'minimum_before_wrap':low,'maximum_before_wrap':high,
                          'wrapped_intervals_inclusive':wrapped,'unknown_byte_overlap':False})
    require(envelopes[1]['maximum_before_wrap']==0xF8BF,'Live random maximum changed')

    return {
        'schema':1,'topic':'Four unresolved scenery bytes: bounded access audit',
        'image':{'origin':ORIGIN,'size':SIZE,'sha256':SHA256},
        'scope':{
            'source_instruction_count':len(rows),'source_code_bytes':40378,
            'numeric_instruction_census_sha256':sha(canonical),
            'numeric_census_format':'Ascending address:uppercase mnemonic:lowercase opcode hex, newline separated',
            'explicit_operand_records':sum(map(len,decoded.values())),
            'fixed_address_kinds':['absolute_short','absolute_long','pc_relative'],
            'state_window_start':WINDOW[0],'state_window_end_exclusive':WINDOW[1],
            'state_window_fixed_operands':len(fixed),'state_window_instruction_sites':234,
            'state_window_access_counts':dict(sorted(Counter(x['access'] for x in fixed).items())),
            'overlapping_memory_operands':len(overlapping),'overlapping_reads':0,'overlapping_wider_accesses':0,
            'lower_scalar_state_address_formations':forming,
            'long_immediate_values_in_state_window':immediate_bases,
            'nearby_address_formation_count':sum(x['access']=='address' for x in fixed),
            'pinned_instruction_count':len(evidence),'pinned_block_count':len(blocks)},
        'fields':fields,
        'basic_group_default_producer':{
            'writer':0x192CC,'byte_shift':0x192C4,'table_address':0x1936A,'table_bytes':defaults,
            'event_id_table_address':0x19366,'event_id_table_bytes':event_ids,
            'ordinary_entry_paths':paths,'direct_default_table_writers':default_writes,
            'ordinary_conclusion':'Each established bounded entry path selects a loaded zero default for $1885D.',
            'raw_entry_formula':'index.W = (incoming.W & $FF00) | ((incoming.W & $00FF) >> 3); address = $1936A + s16(index.W)',
            'raw_word_cases_examined':65536,'raw_distinct_table_read_addresses':len(raw_addresses),
            'raw_table_read_minimum':min(raw_addresses),'raw_table_read_maximum':max(raw_addresses),
            'raw_table_reads_touch_unknown_bytes':False,'raw_entry_examples':raw_cases,
            'qualification':'LSR.B preserves bits 8..15. Zero is not a contract for arbitrary direct entry; table bytes are those in the pinned loaded image.'},
        'bounded_water_views':views,'foam_mask_read_sites':foam_reads,
        'generic_indexed_read_envelopes':envelopes,
        'direct_state_window_operands':fixed,
        'evidence_blocks':blocks,'instruction_evidence':[evidence[a] for a in sorted(evidence)],
        'limits':[
            'No semantic names are assigned to the four bytes, and no dead/unused-memory conclusion is made.',
            'The direct inventory covers the fixed decoded instruction census, not undecoded data or newly generated/patched code.',
            'Wide absolute and PC-relative operands are checked by full byte span, including MOVEM register counts.',
            'Operand access describes functional value use, not a bus-cycle trace; CLR is classified by its zero-store effect.',
            'Register-relative and indexed EAs have no global register-value propagation; only the separately documented bounded views are resolved.',
            'LEA/PEA address formation and long immediate constants are inventoried, but absence of either does not exclude a computed pointer.',
            'Implicit stack traffic, arbitrary pointer arguments, mutable stream pointers, out-of-contract indexes, interrupt interleaving and chipset DMA are not globally modeled.',
            'Loaded zero values and bounded direct writes do not prove that the fields remain zero throughout an arbitrary execution.',
            'The residual random envelope is conditional on entering that body; an ordinary live call path is not established.',
            'No live game, Amiga execution, hardware trace or complete whole-program reachability proof is claimed.'
        ]
    }


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--image',type=Path,default=PROJECT/'build/reconstructed.bin')
    parser.add_argument('--source',type=Path,default=PROJECT/'source/ikplus.asm')
    parser.add_argument('--check',action='store_true')
    args=parser.parse_args()
    try:
        result=build(args.image.read_bytes(),args.source.read_text())
        output=json.dumps(result,indent=2)+'\n'
        if args.check:require(OUTPUT.read_text()==output,'Maintained unresolved-scenery-state.json differs')
        else:OUTPUT.write_text(output)
    except (ValueError,OSError,TypeError,KeyError) as error:
        parser.exit(1,f'FAIL: {error}\n')
    scope=result['scope']
    print(f"PASS: {scope['source_instruction_count']} instructions; "
          f"{scope['state_window_fixed_operands']} state-window operands; "
          f"{scope['overlapping_memory_operands']} byte writers; no direct reader established")


if __name__=='__main__':main()
