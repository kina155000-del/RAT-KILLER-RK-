# Rat Killer collector artwork
The original ImageGen cover grid is 12 fictional, original graphic-novel designs
in a 4×3 atlas, generated for this house. It is not a scan of the reference shelves.
The titles are SKYWARD, NIGHT SIGNAL, HOLLOW, BLUE TIDE, NOVA, EMBER, CAT DAYS,
ORBIT, THORNS, ALBA, ECHO and MOSS.

Rebuild original house furniture:
```sh
python tools/build_collector_atlas.py tools/art_sources/collector_covers_source.png
blender -b -t 4 --python tools/build_house_reconstruction.py
python tools/share_collector_atlas.py
python tools/generate_house_geometry.py
```

The runtime uses one 1024×1024 lossless texture atlas, shared by four physical
room GLBs. GLB materials carry the actual UV-mapped paper covers/spines and
separate page blocks. The original grid is excluded from Godot import via
.gdignore, and the sharing step removes duplicate embedded atlas copies.
