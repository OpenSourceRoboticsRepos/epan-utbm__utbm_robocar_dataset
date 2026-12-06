"""Per-topic message counts/rates of a whole rosbag from its index section only (connection + chunk-info
records after index_pos), so the rate table needs ~1 MB instead of the 3.1 GB bag. Usage: baginfo_tail.py <tail.bin>"""
import struct,sys
d=open(sys.argv[1],'rb').read(); p=0
def fields(b):
    out={};i=0
    while i<len(b):
        n=struct.unpack_from('<I',b,i)[0];i+=4; f=b[i:i+n];i+=n
        k,v=f.split(b'=',1); out[k.decode()]=v
    return out
conns={};counts={};tmin=None;tmax=None;nch=0
while p<len(d):
    hl=struct.unpack_from('<I',d,p)[0];p+=4;h=fields(d[p:p+hl]);p+=hl
    dl=struct.unpack_from('<I',d,p)[0];p+=4;data=d[p:p+dl];p+=dl
    op=bytearray(h['op'])[0]
    if op==7:
        c=struct.unpack('<I',h['conn'])[0]; df=fields(data)
        conns[c]=(df['topic'].decode(),df['type'].decode())
    elif op==6:
        nch+=1
        st=struct.unpack('<II',h['start_time']);et=struct.unpack('<II',h['end_time'])
        s=st[0]+st[1]*1e-9;e=et[0]+et[1]*1e-9
        tmin=s if tmin is None else min(tmin,s);tmax=e if tmax is None else max(tmax,e)
        n=struct.unpack('<I',h['count'])[0]
        for j in range(n):
            c,k=struct.unpack_from('<II',data,8*j);counts[c]=counts.get(c,0)+k
dur=tmax-tmin
print('chunks %d start %.3f end %.3f duration %.1f s'%(nch,tmin,tmax,dur))
for c in sorted(conns):
    t,ty=conns[c];n=counts.get(c,0);print('%-40s %-34s %8d msgs %7.2f Hz'%(t,ty,n,n/dur))
