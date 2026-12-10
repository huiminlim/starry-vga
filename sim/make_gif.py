"""Join the PPM frames from vga_sim into an animated GIF."""
import glob
import sys

from PIL import Image

frames_dir, out_file = sys.argv[1], sys.argv[2]
delay_ms = int(sys.argv[3]) if len(sys.argv) > 3 else 33

files = sorted(glob.glob(f"{frames_dir}/frame*.ppm"))
if not files:
    sys.exit("No frames found")
frames = [Image.open(f).convert("RGB") for f in files]

# RGB222 has at most 64 colours, so an exact palette needs no dithering.
colours = sorted({c for im in frames for _, c in im.getcolors(64 * 64)})
palette = Image.new("P", (1, 1))
flat = [v for c in colours for v in c]
palette.putpalette(flat + [0] * (768 - len(flat)))
indexed = [im.quantize(palette=palette, dither=Image.Dither.NONE) for im in frames]

indexed[0].save(out_file, save_all=True, append_images=indexed[1:],
                duration=delay_ms, loop=0, optimize=True, disposal=1)
print(f"{out_file}: {len(indexed)} frames, {len(colours)} colours")
