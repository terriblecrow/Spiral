from pathlib import Path
root=Path('cases')
root.mkdir(exist_ok=True)
audio=bytes(300*2352)
data=bytearray(300*2048)
data[:15]=b'SEGA SEGAKATANA'
data[128:134]=b'SPIRAL'
data[16*2048:16*2048+7]=b'\x01CD001\x01'
for offset in (16*2048+156,20*2048):
 data[offset]=34
 data[offset+2:offset+6]=(11720).to_bytes(4,'little')
 data[offset+6:offset+10]=(11720).to_bytes(4,'big')
 data[offset+32]=1
(root/'a.bin').write_bytes(audio)
(root/'b.bin').write_bytes(data)
(root/'mix.bin').write_bytes(audio+data)
(root/'split.cue').write_text('FILE "a.bin" BINARY\nTRACK 01 AUDIO\nINDEX 01 00:00:00\nFILE "b.bin" BINARY\nTRACK 02 MODE2/2048\nINDEX 01 00:00:00\n')
(root/'single.cue').write_text('FILE "mix.bin" BINARY\nTRACK 01 AUDIO\nINDEX 01 00:00:00\nTRACK 02 MODE2/2048\nINDEX 01 00:04:00\n')
(root/'bad.cue').write_text('FILE "missing.bin" BINARY\n')
(root/'bad.cdi').write_bytes(b'0'*42)
multi=bytearray(data)
for offset in (16*2048+156,20*2048):
 multi[offset+2:offset+6]=(12020).to_bytes(4,'little')
 multi[offset+6:offset+10]=(12020).to_bytes(4,'big')
(root/'track3.bin').write_bytes(multi)
(root/'multi.cue').write_text('REM SESSION 01\nFILE "a.bin" BINARY\nTRACK 01 AUDIO\nINDEX 01 00:00:00\nFILE "a.bin" BINARY\nTRACK 02 AUDIO\nINDEX 01 00:00:00\nREM SESSION 02\nFILE "track3.bin" BINARY\nTRACK 03 MODE2/2048\nREM PREGAP 00:02:00\nINDEX 01 00:00:00\n')
(root/'mode1.bin').write_bytes(bytes(320*2048))
(root/'mode1.cue').write_text('FILE "mode1.bin" BINARY\nTRACK 01 MODE1/2048\nINDEX 01 00:00:00\n')
import zipfile
with zipfile.ZipFile(root/'unsafe.zip','w') as z:z.writestr('../bad.cue',b'bad')

# Two data sessions for recovery tests, with no drive access.
xa=bytearray(data)
for offset in (16*2048+156,20*2048):
 xa[offset+2:offset+6]=(11722).to_bytes(4,'little')
 xa[offset+6:offset+10]=(11722).to_bytes(4,'big')
(root/'xa.bin').write_bytes(xa)
(root/'data.cue').write_text('FILE "b.bin" BINARY\nTRACK 01 MODE2/2048\nINDEX 01 00:00:00\nFILE "xa.bin" BINARY\nTRACK 02 MODE2/2048\nINDEX 01 00:00:00\n')

# Two Mode 2 tracks, one with user data at the very end, no TAO run-out allowance.
for size in (2048,2336,2352):
 raw=bytearray(320*size)
 off={2048:0,2336:8,2352:24}[size]
 for i in range(320):
  if size==2352:raw[i*size+15]=2
  if off:raw[i*size+off-6]=raw[i*size+off-2]=8
 raw[319*size+off+2047]=0x4a
 (root/f'sao{size}.bin').write_bytes(raw)
 (root/f'sao{size}.cue').write_text(f'FILE "sao{size}.bin" BINARY\nTRACK 01 MODE2/{size}\nINDEX 01 00:00:00\nREM SESSION 02\nFILE "b.bin" BINARY\nTRACK 02 MODE2/2048\nREM SPIRAL_LBA 11720\nINDEX 01 00:00:00\n')
