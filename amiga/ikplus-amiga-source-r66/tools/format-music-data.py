#!/usr/bin/env python3
"""Format verified voice fields, music events, descriptors and envelopes.

SOURCE --original IMAGE [--check]. Four disjoint spans retain all 5,118 bytes.
Labels and meaningful comments keep their byte offsets. Mechanical IRA data
address/hex comments are replaced by field/record comments at the new rows;
CPU instruction comments are outside these spans and remain unchanged.
Unknown directives/expressions, changed bytes or misplaced labels fail before
the single possible write. --check is read-only and canonical output is
idempotent. Full assembly remains the final independent byte-fidelity gate.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import runpy

PROJECT=Path(__file__).resolve().parents[1]
ORIGIN=0x600
LABEL=re.compile(r'[ \t]*([A-Za-z_][A-Za-z_0-9]*):[ \t]*(?:;[^\r\n]*)?')
DIRECTIVE=re.compile(r'(DC|DS)\.([BWL])[ \t]+(.+)',re.I)
ADDRESS=re.compile(r'\s*([0-9a-fA-F]{5,6})(?=:|\s|$)')
MECHANICAL=re.compile(r'\s*([0-9a-fA-F]{5,6})(?::\s*([0-9a-fA-F]+))?\s*')
EXPRESSION=re.compile(r'(-?\$[0-9a-fA-F]+|-?[0-9]+|[A-Za-z_][A-Za-z_0-9]*)(?:([+-])(\$[0-9a-fA-F]+|[0-9]+))?')


def require(condition,message):
    if not condition:raise ValueError(message)


def expression(token,labels):
    match=EXPRESSION.fullmatch(token.strip())
    require(match is not None,f'Unsupported music data expression {token!r}')
    def term(value):
        negative=value.startswith('-');value=value[1:] if negative else value
        if value.startswith('$'):result=int(value[1:],16)
        elif value.isdecimal():result=int(value)
        else:
            require(value in labels,f'Unresolved music symbol {value}')
            result=labels[value]
        return -result if negative else result
    value=term(match[1])
    if match[3]:value+=term(match[3])*(1 if match[2]=='+' else -1)
    return value


def label_positions(text):
    result=[];offset=0
    for line in text.splitlines(keepends=True):
        match=LABEL.fullmatch(line.rstrip('\r\n'))
        if match:result.append((match[1],offset,offset+len(line)))
        offset+=len(line)
    return result


def row_comment(address,data,row):
    begin=row['address'];entire=bytes.fromhex(row['bytes']);offset=address-begin
    if not (0<=offset<len(entire) and data and offset+len(data)<=len(entire) and
            offset%row['width']==0 and len(data)%row['width']==0 and
            data==entire[offset:offset+len(data)]):return None
    note=row['note']
    if offset or len(data)!=len(entire):note+=f'; record bytes {offset}..{offset+len(data)-1}'
    return f'{address:05x}: music: {note}'


def parse_segment(segment,start,end,image,labels,rows):
    expected={name:a for name,a in labels.items() if start<=a<end}
    position=start;markers=[];seen=[];data=bytearray()
    for line in segment.splitlines(keepends=True):
        plain=line.rstrip('\r\n');match=LABEL.fullmatch(plain)
        if match:
            require(expected.get(match[1])==position,f'Misplaced or unknown music label {match[1]}')
            seen.append(match[1]);markers.append((position,line));continue
        body,separator,comment=plain.partition(';')
        if not body.strip():
            address=ADDRESS.match(comment) if separator else None
            if address:require(int(address[1],16)==position,'Misplaced standalone music address marker')
            markers.append((position,line));continue
        directive=DIRECTIVE.fullmatch(body.strip())
        require(directive is not None,f'Unexpected content in music data at ${position:05X}')
        annotated=ADDRESS.match(comment) if separator else None
        require(annotated is not None and int(annotated[1],16)==position,'Missing/incorrect music data row address')
        operation,size,operands=directive.groups();width={'B':1,'W':2,'L':4}[size.upper()]
        if operation.upper()=='DS':
            count=expression(operands,labels)
            require(0<count*width<=end-position,'Music DS span crosses boundary')
            emitted=bytes(count*width)
        else:
            values=[expression(token,labels) for token in operands.split(',')]
            require(values and all(-(1<<(8*width-1))<=v<(1<<(8*width)) for v in values),'Out-of-range music literal')
            emitted=b''.join((v&((1<<(8*width))-1)).to_bytes(width,'big') for v in values)
        require(position+len(emitted)<=end and emitted==image[position-ORIGIN:position-ORIGIN+len(emitted)],
                f'Music source bytes differ from reference at ${position:05X}')
        mechanical=MECHANICAL.fullmatch(comment)
        if mechanical and mechanical[2]:
            require(mechanical[2].lower()==emitted.hex(),'Music raw-hex comment differs from emitted data')
        owner=next((r for r in rows if r['address']<=position<r['address']+len(r['bytes'])//2),None)
        canonical=row_comment(position,emitted,owner) if owner else None
        if not mechanical and comment!=canonical:
            indent=re.match(r'[ \t]*',plain)[0]
            newline='\r\n' if line.endswith('\r\n') else '\n'
            markers.append((position,indent+';'+comment+newline))
        data.extend(emitted);position+=len(emitted)
    require(position==end and bytes(data)==image[start-ORIGIN:end-ORIGIN],'Incomplete music span')
    require(seen==[n for n,_ in sorted(expected.items(),key=lambda p:p[1])],'Missing/repeated/out-of-order music label')
    return markers


def emit_segment(rows,markers,start,end,newline):
    at={}
    for address,line in markers:
        require(start<=address<=end,'Music marker outside span')
        at.setdefault(address,[]).append(line)
    result=[]
    for row in rows:
        first=row['address'];width=row['width'];last=first+len(row['bytes'])//2
        cuts=sorted({first,last,*[a for a in at if first<a<last]})
        require(all((a-first)%width==0 for a in cuts),'Music marker splits a scalar field')
        for left,right in zip(cuts,cuts[1:]):
            result.extend(at.pop(left,[]))
            i=(left-first)//width;j=(right-first)//width
            operands=[symbol or f'${value:0{width*2}X}' for value,symbol in zip(row['values'][i:j],row['symbols'][i:j])]
            data=bytes.fromhex(row['bytes'])[left-first:right-first]
            comment=row_comment(left,data,row);require(comment is not None,'Invalid output music row')
            result.append('\tDC.'+{1:'B',2:'W',4:'L'}[width]+'\t'+','.join(operands)+'\t;'+comment+newline)
    result.extend(at.pop(end,[]));require(not at,'Unemitted music comment/label marker')
    return ''.join(result)


def format_source(text,image):
    analyzer=runpy.run_path(str(PROJECT/'tools/analyze-music-layout.py'))
    catalog=analyzer['extract'](image,text)
    require(catalog==json.loads((PROJECT/'docs/music-layout.json').read_text()),'Music layout catalog is stale')
    labels,_=analyzer['configured_labels']();positions=label_positions(text)
    newline='\r\n' if '\r\n' in text else '\n';changes=[]
    for span in catalog['spans']:
        start,end=span['start'],span['end_exclusive']
        require(labels.get(span['start_label'])==start and labels.get(span['end_label'])==end,'Configured music boundary changed')
        first=[p for p in positions if p[0]==span['start_label']];last=[p for p in positions if p[0]==span['end_label']]
        require(len(first)==len(last)==1 and first[0][1]<last[0][1],'Missing/duplicate/reversed music boundary')
        left,right=first[0][1],last[0][1]
        # The following label must retain its actual addressed-row anchor.
        tail=text[last[0][2]:]
        for line in tail.splitlines():
            body,sep,comment=line.partition(';')
            if not body.strip() or LABEL.fullmatch(line):continue
            marker=ADDRESS.match(comment) if sep else None
            require(marker is not None and int(marker[1],16)==end,'Music end label moved from its row')
            break
        else:raise ValueError('Music boundary has no following data row')
        rows=[r for r in catalog['rows'] if start<=r['address']<end]
        markers=parse_segment(text[left:right],start,end,image,labels,rows)
        formatted=emit_segment(rows,markers,start,end,newline)
        # Reparse emitted rows independently before touching the source file.
        reparsed=parse_segment(formatted,start,end,image,labels,rows)
        require(reparsed==markers,'Music formatting altered a meaningful marker or its byte offset')
        changes.append((left,right,formatted))
    require(all(a[1]<=b[0] for a,b in zip(changes,changes[1:])),'Music source spans overlap')
    for left,right,replacement in reversed(changes):text=text[:left]+replacement+text[right:]
    return text


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source',type=Path)
    parser.add_argument('--original',required=True,type=Path)
    parser.add_argument('--check',action='store_true')
    args=parser.parse_args()
    try:
        text=args.source.read_bytes().decode('utf-8');formatted=format_source(text,args.original.read_bytes())
        if args.check:require(formatted==text,'Music source is not in canonical form')
        elif formatted!=text:args.source.write_bytes(formatted.encode('utf-8'))
    except (ValueError,KeyError,OSError) as error:parser.exit(1,f'FAIL: {error}\n')
    print('PASS: four music spans preserve all 5,118 bytes, labels and meaningful comments')


if __name__=='__main__':main()
