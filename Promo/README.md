# The promo film

Everything in it is drawn by Vega itself; the scenes are in `Source/ReviewPromo.swift`, the camera and lens in `Source/ReviewFilm.swift`. Neither is part of the finished app. The music is made by `music.py` (needs numpy and scipy), so there are no rights to clear. 140 BPM, 104 beats, 60 frames a second.

    bash build.sh dev
    V=~/Library/Caches/VegaBuild/dev/Vega.app/Contents/MacOS/Vega
    $V --check --promo sheet --parts Promo/parts --out . --at 12,30,69        # single moments, in beats
    $V --check --promo film --parts Promo/parts --out . --name wide --shots 24 --at 0,2674
    $V --check --promo film --width 1080 --tall 1920 --parts Promo/parts --out . --name tall --shots 24 --at 0,2674
    python3 music.py music.wav && afconvert -f m4af -d aac -b 320000 music.wav music.m4a
    swiftc mux.swift -o mux && ./mux wide.mp4 music.m4a Vega-Promo.mp4
