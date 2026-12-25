#!/bin/bash
set -eu
cd "$(dirname "$0")"
export TMPDIR="$PWD/Build/"
mkdir -p Build
python3 -B - <<'PY'
import wave,math,struct
with wave.open('Build/Pulse.wav','wb') as w:
 w.setparams((1,2,44100,0,'NONE',''))
 w.writeframes(b''.join(struct.pack('<h',int(4000*math.sin(i*math.pi*120/44100)*math.exp(-(i%22050)/1500))) for i in range(44100*12)))
PY
swiftc -enable-bare-slash-regex -module-cache-path "$PWD/Build/modules" Source/Words.swift Source/Sync.swift Source/Score.swift Source/Feel.swift Source/Vibe.swift Source/Artists.swift Source/Curve.swift Source/Colors.swift Source/Lyrics.swift Source/Spelling.swift Source/Titles.swift Source/YouTube.swift Source/Align.swift Tests/main.swift -o Build/test
Build/test
python3 -B - <<'PY'
import wave,math,struct
with wave.open('Build/Second.wav','wb') as w:
 w.setparams((1,2,44100,0,'NONE',''))
 w.writeframes(b''.join(struct.pack('<h',int(2000*math.sin(i*math.pi*240/44100))) for i in range(44100*4)))
PY
