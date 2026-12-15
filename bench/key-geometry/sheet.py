"""sheet.py out.png cols x y w h (points) scale file...  A contact sheet of one part of many screenshots."""
import sys,zlib,struct
from drawn import Picture
def png(path,w,h,rows):
    c=lambda t,d:struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d))
    open(path,'wb').write(b'\x89PNG\r\n\x1a\n'+c(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+c(b'IDAT',zlib.compress(b''.join(b'\0'+bytes(r) for r in rows)))+c(b'IEND',b''))
def main(out,cols,x,y,w,h,step,files):
    k=3; tw,th=int(w*k/step),int(h*k/step); rn=(len(files)+cols-1)//cols
    canvas=[bytearray(b'\xff'*(3*(tw+6)*cols)) for _ in range(rn*(th+6))]
    for i,f in enumerate(files):
        p=Picture(f); ox,oy=(i%cols)*(tw+6),(i//cols)*(th+6)
        for r in range(th):
            row=canvas[oy+r]
            for c in range(tw):
                o=3*(ox+c); row[o:o+3]=bytes(p[min(p.width-1,int(x*k+c*step)),min(p.height-1,int(y*k+r*step))])
    png(out,(tw+6)*cols,rn*(th+6),canvas)
if __name__=='__main__':
    a=sys.argv; main(a[1],int(a[2]),*map(float,a[3:8]),a[8:])
