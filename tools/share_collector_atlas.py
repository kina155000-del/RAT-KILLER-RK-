"""Replace repeated GLB embedded copies with one relative external atlas.
GLB stays binary; preserves all mesh offsets/accessors and all other images.
"""
import struct,json,pathlib,sys
ROOT=pathlib.Path(__file__).resolve().parents[1]/'assets/house'
for path in sorted(ROOT.glob('rebuild_*.glb')):
 data=path.read_bytes();magic,version,length=struct.unpack_from('<III',data)
 assert magic==0x46546c67 and version==2 and length==len(data)
 n,typ=struct.unpack_from('<II',data,12);j=json.loads(data[20:20+n]);p=20+n
 m,t=struct.unpack_from('<II',data,p);bin=data[p+8:p+8+m]
 image=next((i for i in j.get('images',[]) if i.get('name')=='collector_atlas' and 'bufferView' in i),None)
 if image is None:continue
 v_id=image.pop('bufferView');view=j['bufferViews'][v_id]
 start=view.get('byteOffset',0);end=(start+view['byteLength']+3)//4*4
 assert start%4==0 and end<=len(bin) and bin[start:start+8]==b'\x89PNG\r\n\x1a\n'
 assert all(a.get('bufferView')!=v_id for a in j.get('accessors',[])),v_id
 assert all(v.get('byteOffset',0)+v['byteLength']<=start or v.get('byteOffset',0)>=end or i==v_id for i,v in enumerate(j['bufferViews']))
 image.pop('mimeType',None);image['uri']='collector_atlas.png'
 # Replace old image with 4 unused padding bytes, retaining stable view ids.
 delta=end-start-4;view['byteLength']=4
 for i,v in enumerate(j['bufferViews']):
  if i!=v_id and v.get('byteOffset',0)>=end:v['byteOffset']-=delta
 bin=bin[:start]+b'\x00'*4+bin[end:];j['buffers'][0]['byteLength']=len(bin)
 jbytes=json.dumps(j,separators=(',',':'),ensure_ascii=False).encode();jbytes+=b' '*((-len(jbytes))%4)
 total=12+8+len(jbytes)+8+len(bin)
 path.write_bytes(struct.pack('<III',magic,2,total)+struct.pack('<II',len(jbytes),0x4e4f534a)+jbytes+struct.pack('<II',len(bin),0x004e4942)+bin)
 print(path.name,'saved',delta,'bytes, shared texture')
