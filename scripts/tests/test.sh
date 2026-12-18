set -e

GW="gw --bt"

rm -rf .test
mkdir -p .test
pushd .test

# IBM
dd if=/dev/urandom of=olivetti_m20.img bs=1024 count=280
$GW convert --format=olivetti.m20 olivetti_m20.img a.imd
$GW convert --format=olivetti.m20 a.imd a1.hfe
$GW convert a.imd a2.hfe
$GW convert --format=olivetti.m20 a1.hfe a1.img
$GW convert --format=olivetti.m20 a2.hfe a2.img
diff -u a1.img a2.img
# Punch padding holes in the original IMG before we diff
for i in 1 3 5 7 9 11 13 15 17 19 21 23 25 27 29 31 ; do
    dd if=/dev/zero of=olivetti_m20.img bs=128 seek=$i count=1 conv=notrunc;
done
diff -u a1.img olivetti_m20.img

# Amiga
dd if=/dev/urandom of=a.adf bs=1024 count=880
mkdir a
$GW convert a.adf a/00.0.raw
$GW convert a/00.0.raw b.adf
diff -u a.adf b.adf

# C64
dd if=/dev/urandom of=a.d64 bs=256 count=683
$GW convert --tracks=c=0-34 a.d64 a.scp::revs=1
$GW convert a.scp b.d64
diff -u a.d64 b.d64

# Mac
dd if=/dev/urandom of=a.img bs=1024 count=800
$GW convert --format=mac.800 a.img a.scp::revs=1
$GW convert --format=mac.800 a.scp b.img
diff -u a.img b.img

# Bitcell
$GW convert --format=raw.250 a.scp a.hfe

# DEC-RX02
dd if=/dev/urandom of=rx02.img bs=256 count=2002
$GW convert --format=dec.rx02 rx02.img rx02_a.scp
$GW convert --format=dec.rx02 rx02_a.scp rx02_a.img 2>&1 | tee rx02.log
diff -u rx02.img rx02_a.img
grep Unknown rx02.log && exit 1

# FDI import
echo -en "\x00\x00\x00\x00\x90\x00\x00\x00" >a.fdi
echo -en "\x00\x10\x00\x00\x00\x40\x13\x00" >>a.fdi
echo -en "\x00\x04\x00\x00\x08\x00\x00\x00" >>a.fdi
echo -en "\x02\x00\x00\x00\x4d\x00\x00\x00" >>a.fdi
dd if=/dev/zero of=a.fdi bs=16 seek=2 count=254
dd if=/dev/urandom of=a.img bs=4096 count=308
cat a.img >>a.fdi
$GW convert a.fdi a.scp
$GW convert --format=pc98.2hd a.scp b.img
diff -u a.img b.img

# IBM scan: explicitly selected cylinder beyond default geometry (#623)
python3 - <<'EOF'
import struct
from pathlib import Path
p = [bytes([0x11,0,0x22,0]) * 510 + b'HEAD0END', bytes(4) + b'\x5a' * 2036 + b'HEAD1END']
p79 = bytes([0x33,0x44]) * 252 + b'CYL79END'
p255 = bytes([0x77,0x88]) * 252 + b'C255TEST'
d = b'IMD 1.18: test\r\n\x1a'
for h in range(2):
    d += struct.pack('5B', 5, 80, h, 1, 4) + b'\x01\x01' + p[h]
Path('c80.imd').write_bytes(d)
Path('c80.bin').write_bytes(p[0] + p[1])
Path('c80h1.bin').write_bytes(p[1])
Path('c79.imd').write_bytes(b'IMD 1.18: test\r\n\x1a'
    + struct.pack('5B', 5, 79, 0, 1, 2) + b'\x01\x01' + p79)
Path('c79.bin').write_bytes(p79)
Path('c85.imd').write_bytes(b'IMD 1.18: test\r\n\x1a'
    + struct.pack('5B', 5, 85, 0, 1, 2) + b'\x01\x01' + p255)
Path('c255.imd').write_bytes(b'IMD 1.18: test\r\n\x1a'
    + struct.pack('5B', 5, 255, 0, 1, 2) + b'\x01\x01' + p255)
Path('c255.bin').write_bytes(p255)
Path('custom.cfg').write_text('disk ibm.scan\n    cyls = 80\n    heads = 2\n    tracks * ibm.scan\n    end\nend\n')
EOF
$GW convert c80.imd c80.hfe
$GW convert c79.imd c79.hfe
$GW convert --tracks=c=85:h=0 c85.imd c85.hfe
$GW convert --format=ibm.scan --tracks=c=80:h=0-1 c80.hfe c80.img
cmp c80.img c80.bin
$GW convert --format=IBM.SCAN --tracks=c=80:h=0-1 c80.hfe c80uc.img
cmp c80uc.img c80.bin
$GW convert --format=ibm.scan --tracks=c=80:h=0-1 c80.hfe c80b.imd
$GW convert --format=ibm.scan --tracks=c=80:h=1 c80.hfe c80h1.img
cmp c80h1.img c80h1.bin
$GW convert --format=ibm.scan c80.hfe c80def.img
test ! -s c80def.img
$GW convert --diskdefs=custom.cfg --format=ibm.scan --tracks=c=80:h=0-1 c80.hfe c80custom.img
test ! -s c80custom.img
$GW convert --format=ibm.scan --tracks=c=79:h=0 --out-tracks=step=2 c79.hfe c79s2.img
cmp c79s2.img c79.bin
$GW convert --format=ibm.scan --tracks=c=0,10000000:h=0 --out-tracks=c=0 c80.hfe c0narrow.img
$GW convert --format=ibm.scan --tracks=c=255:h=0 c255.imd c255b.imd
$GW convert --format=ibm.scan --tracks=c=85:h=0 --out-tracks=step=3 c85.hfe c255step.imd
if $GW convert --format=ibm.scan --tracks=c=0,10000000:h=0 c80.hfe c_oob.img >oob.log 2>&1; then
    exit 1
fi
grep -q 'cyls out of range' oob.log
python3 - <<'EOF'
from pathlib import Path
import greaseweazle.codec.codec
from greaseweazle.image.imd import IMD
img = IMD.from_file('c80b.imd', None, {})
p = Path('c80.bin').read_bytes()
for h in range(2):
    t = img.get_track(80, h)
    assert len(t.sectors) == 1 and t.sectors[0].idam.n == 4
    assert t.sectors[0].dam.data == p[h*2048:(h+1)*2048]
assert img.get_track(79, 0) is None
p255 = Path('c255.bin').read_bytes()
for fn in ('c255b.imd', 'c255step.imd'):
    img255 = IMD.from_file(fn, None, {})
    t255 = img255.get_track(255, 0)
    assert t255 is not None and len(t255.sectors) == 1
    assert t255.sectors[0].dam.data == p255
EOF

popd
