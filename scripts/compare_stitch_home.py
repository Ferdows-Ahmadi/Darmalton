"""Create reproducible Stitch homepage overlays, heatmaps and a geometry table."""

import argparse
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageOps, ImageStat

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "tmp/stitch-home"


def compare(source: Path, output: Path, baseline: str, candidate: str):
    output.mkdir(parents=True, exist_ok=True)
    for size in ("390x884", "full"):
        images = []
        for stem in ("stitch-normalized", baseline, candidate):
            with Image.open(source / f"{stem}-{size}.png") as image:
                images.append(image.convert("RGB"))
        reference, previous, corrected = images
        if reference.size != previous.size or reference.size != corrected.size:
            raise ValueError(
                "Browser and Flutter must agree on viewport and pixel ratio."
            )
        w, h = reference.size
        panel = Image.new("RGB", (w * 3, h + 72), "#ffffff")
        draw = ImageDraw.Draw(panel)
        for i, (label, frame) in enumerate(
            zip(
                ("Stitch (normalized)", "Flutter before", "Flutter corrected"),
                (reference, previous, corrected),
            )
        ):
            panel.paste(frame, (w * i, 72))
            draw.text((w * i + 20, 24), label, fill="#181715", font_size=30)
        panel.save(output / f"comparison-{size}.png")
        old = ImageChops.difference(reference, previous)
        new = ImageChops.difference(reference, corrected)

        def heatmap(diff):
            return ImageOps.colorize(
                diff.convert("L").point(lambda v: min(v * 3, 255)),
                "#111121",
                "#ff9b18",
                "#b9183c",
            )

        heatmap(old).save(output / f"heatmap-before-{size}.png")
        heatmap(new).save(output / f"heatmap-{size}.png")
        Image.blend(reference, corrected, 0.5).save(output / f"overlay-{size}.png")

        def error(diff):
            return round(sum(ImageStat.Stat(diff).mean) / 3, 2)

        print(
            f"{size} normalized-reference RGB mean absolute error (0-255): {error(old)} -> {error(new)}"
        )
    styles = json.loads((source / "reference-metrics.json").read_text(encoding="utf8"))
    before = json.loads((source / f"{baseline}-full.json").read_text(encoding="utf8"))
    after = json.loads((source / f"{candidate}-full.json").read_text(encoding="utf8"))
    for measures, stage in ((before, baseline), (after, candidate)):
        viewport = json.loads(
            (source / f"{stage}-390x884.json").read_text(encoding="utf8")
        )
        measures["navigation"] = viewport["navigation"]

    def box(d, k):
        if k not in d:
            return "—"
        item = d[k]
        return " / ".join(f"{item[a]:.1f}" for a in ("x", "y", "w", "h"))

    lines = [
        "| Component | Export | Previous Flutter | Corrected Flutter |",
        "| --- | --- | --- | --- |",
    ]
    for k in styles:
        lines.append(f"| {k} | {box(styles, k)} | {box(before, k)} | {box(after, k)} |")
    (output / "geometry.md").write_text("\n".join(lines) + "\n", encoding="utf8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=OUT)
    parser.add_argument("--output", type=Path, default=OUT)
    parser.add_argument("--baseline", default="previous")
    parser.add_argument("--candidate", default="corrected")
    args = parser.parse_args()
    compare(args.source, args.output, args.baseline, args.candidate)
