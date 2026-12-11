#!/usr/bin/env python3
"""Audit readable music data, including fragments outside the initial lists.

The R6 catalog remains the authority for the four initial pattern lists and
their referenced views. This pass independently decodes the intervening data
with the same byte-pinned command grammar. A parseable unlisted record is not
a demonstrated runtime entry. --check compares the generated catalog without
writing; otherwise only docs/music-layout.json is written.
"""
from __future__ import annotations

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re

PROJECT = Path(__file__).resolve().parents[1]
ORIGIN = 0x600
IMAGE_SIZE = 362496
IMAGE_SHA256 = '009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d'
CATALOG_SHA256 = 'afceef0245bd99c45df0125379e67570ed7c0cbe6c70922cacc435346e49035f'
SPANS = (
    ('voice state and bootstrap',0xD5D4,0xD6D6,'MusicChannel0State','MusicChannel1PatternList'),
    ('music event records',0xE756,0xF886,'MusicUnlistedPatternE756','MusicInstrumentDescriptorF886'),
    ('instrument descriptor records',0xF886,0xF964,'MusicInstrumentDescriptorF886','MusicDescriptorRegionEnd'),
    ('volume envelope words',0xFA06,0xFAF4,'MusicEnvelopeFA06','MusicAudio3DummyRegisters'),
)
COMMANDS = {
    0x00:('return from service',2),0x04:('select descriptor',6),
    0x08:('advance pattern',2),0x0C:('select envelope',6),
    0x10:('set period slide',10),0x14:('set pitch modulation',14),
    0x18:('clear period slide',2),0x1C:('clear pitch modulation',2),
    0x20:('rest',4),0x24:('clear CIA bit 1',2),0x28:('set CIA bit 1',2),
}
INSTRUCTION = re.compile(
    r'^\s+(?!(?:DC|DS)\.[BWL](?:\s|$))(\S+)\s*([^;]*?)'
    r'\s*;([0-9a-fA-F]{5,6}):\s*([0-9a-fA-F]+)\s*$',re.M)


def require(condition,message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def configured_labels():
    labels,addresses={},{}
    for path in [PROJECT/'disassembly/ikplus.cnf',*sorted((PROJECT/'disassembly/annotations').glob('*.cnf'))]:
        for line in path.read_text().splitlines():
            m=re.fullmatch(r'(?:LABEL|SYMBOL)\s+(\w+)\s+\$([0-9a-fA-F]+)',line)
            if m:
                name,address=m[1],int(m[2],16)
                require(name not in labels and address not in addresses,'Maintained label collision')
                labels[name],addresses[address]=address,name
    return labels,addresses


def extract(image,source):
    require(len(image)==IMAGE_SIZE and sha(image)==IMAGE_SHA256,'Unexpected retail image')
    old=json.loads((PROJECT/'docs/music-data.json').read_text())
    require(sha(json.dumps(old,sort_keys=True,separators=(',',':')).encode())==CATALOG_SHA256,
            'The retained music catalog changed')
    instructions={int(m[3],16):{'mnemonic':m[1].upper(),'bytes':m[4].lower()} for m in INSTRUCTION.finditer(source)}
    anchors=[]
    for evidence in old['code_evidence']:
        a=evidence['runtime_address'];encoded=evidence['bytes_hex'].lower()
        require(instructions.get(a)=={'mnemonic':evidence['mnemonic'].upper(),'bytes':encoded},
                f'Music instruction anchor changed at ${a:05X}')
        require(image[a-ORIGIN:a-ORIGIN+len(encoded)//2].hex()==encoded,'Music opcode differs from image')
        anchors.append({'address':a,'mnemonic':evidence['mnemonic'].upper(),'bytes':encoded})
    symbols={x['runtime_address']:x['label'] for x in old['symbols']}
    def raw(a,n):
        require(ORIGIN<=a<a+n<=ORIGIN+len(image),'Data request outside reference image')
        return image[a-ORIGIN:a-ORIGIN+n]
    def value(a,n=2):return int.from_bytes(raw(a,n),'big')
    def row(a,width,values,note,pointer=False):
        data=b''.join(v.to_bytes(width,'big') for v in values)
        require(data==raw(a,len(data)),f'Constructed music row differs at ${a:05X}')
        return {'address':a,'width':width,'values':values,
                'symbols':[symbols.get(v) if pointer and v else None for v in values],
                'bytes':data.hex(),'note':note}
    rows=[];state_fields=[]
    expected_offsets=[0,2,4,6,8,10,12,14,16,18,22,26,30,34,38,42,44,48,50,52,54,56,58,60]
    require([f['offset'] for f in old['state_layout']]==expected_offsets,'Voice field layout changed')
    for channel in old['channel_states']:
        base=channel['runtime_address'];slot=channel['channel']
        require(base==0xD5D4+62*slot and channel['bytes_hex']==raw(base,62).hex(),'Voice record mismatch')
        for field in old['state_layout']:
            a=base+field['offset'];width=field['width_bytes'];v=value(a,width)
            require(width in (2,4),'Unexpected voice field width')
            note=f"voice {slot} +${field['offset']:02X}: {field['field']}"
            if field['offset'] in (58,60):note+='; purpose unresolved; no read in decoded player'
            rows.append(row(a,width,[v],note,pointer=width==4))
            state_fields.append({'channel':slot,'address':a,'offset':field['offset'],'width':width,
                                 'field':field['field'],'initial_value':v})
    for field in old['bootstrap']['fields']:
        a=field['runtime_address'];width=field['width_bytes'];v=value(a,width)
        require(v==field['value'],'Bootstrap field mismatch')
        rows.append(row(a,width,[v],field['role']))

    # Parse every physical event record in the examined area, then separately
    # establish which records belong to the 79 catalogued list-selected views.
    referenced={e['runtime_address']:e for e in old['events']}
    events={};a=0xE756
    while a<0xF886:
        first=value(a)
        if first>100:
            size=4;duration=value(a+2)
            event={'address':a,'kind':'note','period':first,'duration':duration}
            event_rows=[row(a,2,[first,duration],f'period {first}; encoded duration {duration}')]
        else:
            require(first in COMMANDS,f'Undefined music command ${first:04X} at ${a:05X}')
            title,size=COMMANDS[first]
            event={'address':a,'kind':'command','command':first,'command_name':title}
            if first in (4,12):
                pointer=value(a+2,4)
                require(pointer in symbols,'Music command target has no established data label')
                event['pointer']=pointer
                event_rows=[row(a,2,[first],title),row(a+2,4,[pointer],title+' pointer',pointer=True)]
            else:
                words=[value(i) for i in range(a,a+size,2)]
                event_rows=[row(a,2,words,title)]
                if first==0x20:
                    event['duration']=words[1]
                    event_rows[0]['note']+=f'; encoded duration {words[1]}'
                elif first in (0x10,0x14):
                    event['parameters']=words[1:]
                    event_rows[0]['note']+='; state offsets '+('8,10,12,14' if first==0x10 else '50,52,54,56,58,60')
        require(a+size<=0xF886,'Event crosses the examined region boundary')
        event.update(byte_count=size,bytes=raw(a,size).hex(),referenced_by_initial_lists=a in referenced)
        if a in referenced:
            require(referenced[a]['bytes_hex']==event['bytes'] and referenced[a]['byte_count']==size and
                    referenced[a]['kind']==event['kind'],'Referenced event interpretation changed')
        else:
            for r in event_rows:r['note']='unlisted: '+r['note']
        rows.extend(event_rows);events[a]=event;a+=size
    require(a==0xF886 and set(referenced)<=set(events),'Music event coverage is incomplete')
    covered=set()
    for pattern in old['patterns']:
        cursor=pattern['runtime_address'];seen=[]
        while cursor<pattern['end_address_exclusive']:
            require(cursor in events,'Referenced pattern enters inside a record')
            seen.append(cursor);covered.add(cursor);cursor+=events[cursor]['byte_count']
        require(cursor==pattern['end_address_exclusive'] and seen==pattern['event_addresses'],
                'Referenced pattern extent changed')
    require(covered==set(referenced),'Referenced event union changed')
    unlisted_patterns=[]
    for span in old['unreferenced_pattern_area_spans']:
        cursor=span['runtime_address'];end=cursor+span['byte_count']
        require(raw(cursor,span['byte_count']).hex()==span['bytes_hex'],'Unlisted event bytes changed')
        while cursor<end:
            start=cursor;members=[];duration=0
            while True:
                require(cursor in events and cursor<end and cursor not in referenced,'Bad unlisted pattern boundary')
                event=events[cursor];members.append(cursor);duration+=event.get('duration',0)
                cursor+=event['byte_count']
                if event.get('command')==8:break
            require(cursor<=end,'Unlisted pattern exceeds its catalogued gap')
            unlisted_patterns.append({'address':start,'end_exclusive':cursor,'byte_count':cursor-start,
                'name':f'MusicUnlistedPattern{start:X}','events':members,'encoded_duration_sum':duration,
                'initial_list_references':0,'bytes':raw(start,cursor-start).hex()})
        require(cursor==end,'Incomplete unlisted pattern gap')

    # Eighteen consecutive records fit the actual descriptor loader's two
    # layouts. Three remain outside all descriptor commands in initial views.
    descriptors=[];known={d['runtime_address']:d for d in old['instrument_descriptors']}
    unknown={d['runtime_address']:d for d in old['adjacent_unreferenced_descriptor_shaped_records']}
    a=0xF886
    while a<0xF964:
        mode=value(a);size=8 if mode==0 else 14
        require(mode in (0,1),'Unexpected stored descriptor mode')
        require(a in known or a in unknown,'Descriptor partition differs from retained catalog')
        prior=known.get(a,unknown.get(a));require(prior['bytes_hex']==raw(a,size).hex(),'Descriptor bytes changed')
        unlisted=a in unknown;prefix='unlisted descriptor: ' if unlisted else 'descriptor: '
        fields=[(0,2,'mode',False),(2,4,'direct sample' if mode==0 else 'attack sample',True),
                (6,2,'length in words' if mode==0 else 'attack length in words',False)]
        if mode:fields.extend([(8,4,'loop sample',True),(12,2,'loop length in words',False)])
        decoded=[]
        for off,width,title,pointer in fields:
            v=value(a+off,width)
            if pointer:require(v in symbols,'Descriptor sample lacks an established label')
            rows.append(row(a+off,width,[v],prefix+title,pointer=pointer))
            decoded.append({'offset':off,'width':width,'field':title,'value':v})
        descriptors.append({'address':a,'byte_count':size,'mode':mode,'bytes':raw(a,size).hex(),
            'referenced_by_initial_patterns':not unlisted,'fields':decoded,
            'name':known[a]['label'] if not unlisted else f'MusicUnlistedDescriptor{a:X}'})
        a+=size
    require(a==0xF964,'Descriptor partition does not end at $F964')

    envelopes=[];known_envelopes={e['runtime_address']:e for e in old['envelopes']};a=0xFA06
    while a<0xFAF4:
        start=a;words=[]
        while True:
            require(a<0xFAF4,'Envelope lacks a hold marker within the known region')
            word=value(a);words.append(word);a+=2
            if word==255:break
        require(len(words)>=2,'Envelope begins with a hold marker without a previous value')
        listed=start in known_envelopes
        if listed:require(known_envelopes[start]['bytes_hex']==raw(start,a-start).hex(),'Referenced envelope partition changed')
        for offset in range(0,len(words),8):
            vals=words[offset:offset+8]
            note=('envelope' if listed else 'unlisted envelope')+f' words {offset}..{offset+len(vals)-1}'
            if vals[-1]==255:note+=f'; $00FF holds previous value {words[-2]}'
            rows.append(row(start+2*offset,2,vals,note))
        envelopes.append({'address':start,'end_exclusive':a,'byte_count':a-start,'bytes':raw(start,a-start).hex(),
            'words':words,'held_value':words[-2],'referenced_by_initial_patterns':listed,
            'name':known_envelopes[start]['label'] if listed else f'MusicUnlistedEnvelope{start:X}'})
    require(set(known_envelopes)<={x['address'] for x in envelopes},'A referenced envelope start was lost')
    unlisted_envelopes=[x for x in envelopes if not x['referenced_by_initial_patterns']]
    require(sum(x['byte_count'] for x in unlisted_envelopes)==sum(x['byte_count'] for x in old['unreferenced_envelope_area_spans']),
            'Unlisted envelope byte population changed')
    rows.sort(key=lambda x:x['address'])
    for _,start,end,_,_ in SPANS:
        included=[r for r in rows if start<=r['address']<end];position=start
        for r in included:
            require(r['address']==position,'Output music rows contain a gap or overlap')
            position+=len(bytes.fromhex(r['bytes']))
        require(position==end,'Output music rows do not cover the span')
    require(len(events)==1054 and len(unlisted_patterns)==7 and len(descriptors)==18 and len(envelopes)==26,
            'Unexpected music record population')
    additions=[{'address':p['address'],'name':p['name'],'kind':'unlisted event fragment'} for p in unlisted_patterns]
    additions += [{'address':d['address'],'name':d['name'],'kind':'unlisted descriptor-shaped record'}
                  for d in descriptors if not d['referenced_by_initial_patterns']]
    additions += [{'address':e['address'],'name':e['name'],'kind':'unlisted envelope-shaped stream'} for e in unlisted_envelopes]
    additions.append({'address':0xF964,'name':'MusicDescriptorRegionEnd','kind':'observed descriptor-region end'})
    counts=Counter('referenced' if e['referenced_by_initial_lists'] else 'unlisted' for e in events.values())
    return {'schema_version':1,'version':'R16','image_sha256':IMAGE_SHA256,'origin':ORIGIN,
        'retained_music_catalog_sha256':CATALOG_SHA256,
        'scope':'Physical data formatting plus local grammar parsing; initial-list reachability remains defined by the retained R6 catalog.',
        'summary':{'formatted_spans':len(SPANS),'formatted_bytes':sum(z-a for _,a,z,_,_ in SPANS),
            'voice_records':4,'voice_fields':len(state_fields),'bootstrap_bytes':10,
            'event_records':len(events),'referenced_event_records':counts['referenced'],'unlisted_event_records':counts['unlisted'],
            'referenced_pattern_entries':79,'unlisted_pattern_fragments':7,'unlisted_event_bytes':98,
            'descriptor_records':len(descriptors),'referenced_descriptors':15,'unlisted_descriptor_records':3,
            'envelope_streams':len(envelopes),'referenced_envelopes':18,'unlisted_envelope_streams':8,
            'new_data_labels':len(additions),'instruction_anchors':len(anchors),'new_cpu_instruction_bytes':0},
        'spans':[{'name':n,'start':a,'end_exclusive':z,'start_label':s,'end_label':e,'sha256':sha(raw(a,z-a))} for n,a,z,s,e in SPANS],
        'new_labels':sorted(additions,key=lambda x:x['address']),
        'instruction_anchors':anchors,'state_fields':state_fields,'events':[events[a] for a in sorted(events)],
        'unlisted_patterns':unlisted_patterns,'descriptors':descriptors,'envelopes':envelopes,'rows':rows,
        'limits':['Unlisted means outside the four initial lists and their referenced pattern views, not unreachable under every possible runtime state.',
                  'These are music-player data records; no byte is newly classified as a CPU instruction.',
                  'No melody, sound identity, measured duration, hardware playback or live-game behavior is inferred.',
                  'Descriptor lengths are requested playback lengths, not proven asset allocation boundaries.',
                  'Voice offsets +58 and +60 retain unresolved purpose; their formatting does not invent an audible effect.']}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--image',type=Path,default=PROJECT/'build/reconstructed.bin')
    parser.add_argument('--source',type=Path,default=PROJECT/'source/ikplus.asm')
    parser.add_argument('--check',action='store_true')
    args=parser.parse_args()
    try:
        result=extract(args.image.read_bytes(),args.source.read_text());encoded=json.dumps(result,indent=2)+'\n'
        target=PROJECT/'docs/music-layout.json'
        if args.check:require(target.read_text()==encoded,'Maintained music-layout.json differs from extraction')
        else:target.write_text(encoded)
    except (ValueError,KeyError,OSError) as error:parser.exit(1,f'FAIL: {error}\n')
    print(json.dumps({'status':'PASS',**result['summary']},indent=2))


if __name__=='__main__':main()
