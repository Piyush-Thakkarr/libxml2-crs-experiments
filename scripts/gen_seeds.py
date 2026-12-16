#!/usr/bin/env python3
# Writes hand made seeds for the libxml2 reader and schema fuzz harnesses,
# in the input format the harnesses expect (see fuzz/fuzz.c in libxml2).
# usage: gen_seeds.py <reader seed dir> <schema seed dir>
import struct, os, sys
RD, SD = sys.argv[1], sys.argv[2]
def ps(s): return s.replace(b'\\', b'\\\\') + b'\\\n'
def rseed(doc, ents=None):
    o = struct.pack('>I',6)+struct.pack('>I',0)+ps(b'\x01\x01\x01\x01')+ps(b'seed.xml')+ps(doc)
    for u,e in (ents or []): o += ps(u)+ps(e)
    return o
def sseed(xsd,doc): return struct.pack('>I',0)+ps(b'schema.xsd')+ps(xsd)+ps(b'doc.xml')+ps(doc)
R=[]
bad=b''.join(b'</z%d>'%i for i in range(130))
R.append((b'<?xml version="1.0"?>\n<!DOCTYPE r [<!ENTITY a "&b;"><!ENTITY b "&a;">]>\n<r>'+bad+b'&a;</r>',None))
R.append((b'<r>'+b'<a>'*600+b'</a>'*600+b'</r>',None))
dtd=b'<!ENTITY e0 "x">'
for i in range(1,13): dtd+=b'<!ENTITY e%d "&e%d;&e%d;">'%(i,i-1,i-1)
R.append((b'<!DOCTYPE r ['+dtd+b']>\n<r>&e12;</r>',None))
R.append((b'<r '+b' '.join(b'a%d="%d"'%(i,i) for i in range(200))+b'/>',None))
R.append((b'<r '+b' '.join(b'xmlns:n%d="urn:%d"'%(i,i) for i in range(60))+b'><n0:x/></r>',None))
flood=b''.join(b'<!--c%d--><?pi%d ?>'%(i,i) for i in range(120))
R.append((b'<!DOCTYPE r [<!ENTITY a "&b;"><!ENTITY b "&a;">]>\n<r>'+flood+b'&a;</r>',None))
R.append((b'<r>'+b'<x>'*150,None))
R.append((b'<!DOCTYPE r [<!ENTITY big "'+b'A'*2000+b'">]>\n<r>'+b'<![CDATA[z]]>'*50+b'&big;</r>',None))
R.append((b'<r>'+b'<a b="1"/>'*300+b'</r>',None))
R.append((b'<r>'+b'&lt;&gt;&amp;'*300+b'</r>',None))
R.append((b'<?xml version="1.0" encoding="UTF-8"?>\n<r>'+b'\xc3\xa9'*500+b'</r>',None))
R.append((b'<?xml version="1.0"?>\n<!DOCTYPE r SYSTEM "e.ent">\n<r>&ext;</r>',[(b'e.ent',b'<!ENTITY ext "&ext;">')]))
S=[]
elems=b''.join(b'<xs:element name="e%d" type="xs:string"/>'%i for i in range(200))
S.append((b'<xs:schema xmlns:xs="http://www.w3.org/2001/XMLSchema"><xs:element name="root"><xs:complexType><xs:sequence>'+elems+b'</xs:sequence></xs:complexType></xs:element></xs:schema>',b'<root>'+b''.join(b'<e%d>x</e%d>'%(i,i) for i in range(200))+b'</root>'))
at=b''.join(b'<xs:attribute name="a%d" type="xs:string"/>'%i for i in range(100))
S.append((b'<xs:schema xmlns:xs="http://www.w3.org/2001/XMLSchema"><xs:element name="root"><xs:complexType>'+at+b'</xs:complexType></xs:element></xs:schema>',b'<root '+b' '.join(b'a%d="v"'%i for i in range(100))+b'/>'))
S.append((b'<xs:schema xmlns:xs="http://www.w3.org/2001/XMLSchema"><xs:complexType name="t"><xs:sequence><xs:element name="c" type="t" minOccurs="0"/></xs:sequence></xs:complexType><xs:element name="root" type="t"/></xs:schema>',b'<root>'+b'<c>'*40+b'</c>'*40+b'</root>'))
ch=b''.join(b'<xs:element name="c%d" type="xs:string"/>'%i for i in range(150))
S.append((b'<xs:schema xmlns:xs="http://www.w3.org/2001/XMLSchema"><xs:element name="root"><xs:complexType><xs:choice maxOccurs="unbounded">'+ch+b'</xs:choice></xs:complexType></xs:element></xs:schema>',b'<root><c0>x</c0></root>'))
fac=b''.join(b'<xs:enumeration value="v%d"/>'%i for i in range(200))
S.append((b'<xs:schema xmlns:xs="http://www.w3.org/2001/XMLSchema"><xs:simpleType name="t"><xs:restriction base="xs:string">'+fac+b'</xs:restriction></xs:simpleType><xs:element name="root" type="t"/></xs:schema>',b'<root>v0</root>'))
S.append((b'<xs:schema xmlns:xs="http://www.w3.org/2001/XMLSchema"><xs:element name="root" type="t:missing"/></xs:schema>',b'<root/>'))
S.append((b'<xs:schema xmlns:xs="http://www.w3.org/2001/XMLSchema"><xs:complexType name="t"><xs:complexContent><xs:extension base="t"/></xs:complexContent></xs:complexType><xs:element name="root" type="t"/></xs:schema>',b'<root/>'))
os.makedirs(RD,exist_ok=True)
os.makedirs(SD,exist_ok=True)
for i,(d,e) in enumerate(R): open(os.path.join(RD,'z_crafted_%03d'%i),'wb').write(rseed(d,e))
for i,(x,d) in enumerate(S): open(os.path.join(SD,'z_crafted_%03d'%i),'wb').write(sseed(x,d))
print('crafted reader:',len(R),' crafted schema:',len(S))
print('header bytes:', open(os.path.join(RD,'z_crafted_000'),'rb').read(14).hex(' '))
print('reader total:', len(os.listdir(RD)), ' schema total:', len(os.listdir(SD)))
