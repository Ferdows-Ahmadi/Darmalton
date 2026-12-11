"""Render the 41 exported Stitch references and record computed mobile CSS."""

import argparse
import json
from collections import Counter
from hashlib import sha256
from html import escape
from pathlib import Path
from urllib.parse import parse_qs, urlsplit
from zipfile import ZipFile

from build_stitch_evidence import BOARDS, ROOT
from PIL import Image, ImageChops, ImageOps
from playwright.sync_api import sync_playwright

METRICS = """() => {
  const properties = ['display', 'position', 'direction', 'color', 'backgroundColor',
    'backgroundImage', 'opacity', 'fontFamily', 'fontSize', 'fontWeight', 'lineHeight',
    'letterSpacing', 'textAlign', 'padding', 'margin', 'rowGap', 'columnGap', 'border',
    'borderRadius', 'boxShadow', 'aspectRatio', 'objectFit', 'objectPosition',
    'gridTemplateColumns', 'alignItems', 'justifyContent', 'overflow',
    'fontVariationSettings'];
  return {
    title: document.title,
    documentHeight: document.documentElement.scrollHeight,
    fonts: [...new Set([...document.fonts].filter(f => f.status === 'loaded').map(f => f.family))],
    imageCount: document.images.length,
    assetUrls: [...new Set([
      ...[...document.images].map(el => el.src),
      ...[...document.querySelectorAll('[style*=url]')].map(el =>
        el.style.backgroundImage.match(/url\\(["']?(.*?)["']?\\)/)?.[1]).filter(Boolean)
    ])],
    elements: [...document.querySelectorAll('body, body *')].flatMap((el, index) => {
      const r = el.getBoundingClientRect();
      if (!r.width || !r.height || !(el instanceof HTMLElement)) return [];
      const css = getComputedStyle(el);
      return [{ index, tag: el.localName, id: el.id, classes: el.className,
        text: el.childElementCount ? '' : el.textContent.trim(),
        rect: [r.x, r.y, r.width, r.height].map(n => Math.round(n * 100) / 100),
        css: Object.fromEntries(properties.map(p => [p, css[p]])) }];
    })
  };
}"""


COMMERCE_CAPTURES = {
    "v3_cart_final": "cart",
    "v3_checkout_final": "checkout",
    "v3_order_confirmation": "confirmation",
    "v3_detailed_receipt": "receipt",
    "v3_orders_final": "orders",
    "v3_order_tracking": "tracking",
    "v3_order_cancellation_refund_media_viewer": "returns",
    "v3_delivery_addresses_final": "addresses",
    "v3_add_edit_address_coverage": "address-editor",
}
PIXEL_CAPTURES = {
    "v3_homepage_final": "pixel/home-hero-one.png",
    "v3_catalog_final": "pixel/catalogue.png",
    "v3_favorites_final": "pixel/favorites.png",
}


def current_evidence(output, frame, historical):
    if frame == "v3_homepage_final":
        return "home/candidate-390x884.png", (
            '<a href="home/comparison-full.png">Full-height comparison</a> · '
            '<a href="home/overlay-390x884.png">Normalized overlay</a> · '
            '<a href="home/heatmap-390x884.png">Normalized difference</a>'
        )
    if frame in COMMERCE_CAPTURES:
        current = f"commerce/{COMMERCE_CAPTURES[frame]}-fa-390.png"
    else:
        current = f"auth/{historical.removeprefix('fa-')}.png"
    if not (output / current).is_file():
        return "", ""
    with (
        Image.open(output / frame / "browser.png") as reference,
        Image.open(output / current) as candidate,
    ):
        if reference.size != candidate.size:
            return current, ""
        reference, candidate = reference.convert("RGB"), candidate.convert("RGB")
        Image.blend(reference, candidate, 0.5).save(output / frame / "overlay.png")
        grayscale = ImageChops.difference(reference, candidate).convert("L")
        ImageOps.colorize(
            grayscale.point(lambda value: min(value * 3, 255)),
            "#111121",
            "#ffae33",
            "#b9183c",
        ).save(output / frame / "difference.png")
    return current, (
        f'<a href="{frame}/overlay.png">Raw overlay</a> · '
        f'<a href="{frame}/difference.png">Raw difference</a>'
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archives", type=Path, nargs="+")
    parser.add_argument(
        "--output", type=Path, default=ROOT.parent.parent.parent / "tmp/stitch-fidelity"
    )
    parser.add_argument(
        "--vazirmatn-font", type=Path, help="Local variable Vazirmatn TTF"
    )
    parser.add_argument(
        "--symbols-font",
        type=Path,
        help="Local full variable Material Symbols Outlined TTF",
    )
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    frames = {frame: shot for _, rows in BOARDS for *_, frame, shot in rows}
    sources = {}
    for archive in args.archives:
        with ZipFile(archive) as bundle:
            for member in bundle.namelist():
                if not member.endswith("/code.html"):
                    continue
                frame = Path(member).parent.name.removeprefix(
                    "darmalton_signature_terracotta_"
                )
                if frame in sources:
                    raise ValueError(f"Duplicate export for {frame}")
                sources[frame] = (archive.name, bundle.read(member))
    if sources.keys() != frames.keys():
        raise ValueError(
            f"Export and board inventory differ: {sources.keys() ^ frames.keys()}"
        )

    cards = []
    manifest = {}
    local_tailwind = ROOT.parent.parent.parent / "tmp/stitch-home/5bff49eb.bin"
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(
            channel="msedge", args=["--ignore-certificate-errors"]
        )
        page = browser.new_page(
            viewport={"width": 390, "height": 884}, reduced_motion="reduce"
        )
        context = page.context

        def serve(route):
            url = urlsplit(route.request.url)
            fonts = {
                "Vazirmatn": (
                    args.vazirmatn_font,
                    "fonts.gstatic.com/local-vazirmatn.ttf",
                ),
                "Material Symbols Outlined": (
                    args.symbols_font,
                    "fonts.gstatic.com/local-symbols.ttf",
                ),
            }
            for path, host_path in fonts.values():
                if path and url.netloc + url.path == host_path:
                    route.fulfill(
                        path=path,
                        content_type="font/ttf",
                        headers={"access-control-allow-origin": "*"},
                    )
                    return
            if url.scheme in {"file", "data"}:
                route.continue_()
            elif url.hostname == "cdn.tailwindcss.com" and local_tailwind.is_file():
                route.fulfill(
                    path=local_tailwind, content_type="application/javascript"
                )
            elif url.hostname == "fonts.googleapis.com" and (
                families := parse_qs(url.query).get("family")
            ):
                selected = [fonts.get(family.split(":")[0]) for family in families]
                if all(font and font[0] for font in selected):
                    declarations = "\n".join(
                        f'@font-face{{font-family:"{family.split(":")[0]}";font-weight:100 900;src:url(https://{font[1]}) format("truetype");}}'
                        for family, font in zip(families, selected)
                    )
                    if any(
                        family.startswith("Material Symbols Outlined")
                        for family in families
                    ):
                        declarations += """\n.material-symbols-outlined {
  font-family: 'Material Symbols Outlined'; font-weight: normal; font-style: normal;
  letter-spacing: normal; font-feature-settings: 'liga'; text-rendering: optimizeLegibility;
}"""
                    route.fulfill(
                        body=declarations,
                        content_type="text/css",
                        headers={"access-control-allow-origin": "*"},
                    )
                else:
                    route.continue_()
            elif url.hostname in {
                "cdn.tailwindcss.com",
                "fonts.googleapis.com",
                "fonts.gstatic.com",
            }:
                route.continue_()
            else:
                route.abort()

        context.route("**/*", serve)
        for frame, (archive, source) in sources.items():
            directory = output / frame
            directory.mkdir(exist_ok=True)
            original = directory / "original.html"
            original.write_bytes(source)
            page.goto(original.as_uri(), wait_until="domcontentloaded")
            page.evaluate(
                "Promise.race([document.fonts.ready, new Promise(r => setTimeout(r, 6000))])"
            )
            data = page.evaluate(METRICS)
            page.screenshot(path=directory / "browser.png", animations="disabled")
            page.screenshot(
                path=directory / "browser-full.png",
                full_page=True,
                animations="disabled",
            )
            (directory / "css.json").write_text(
                json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8"
            )
            manifest[frame] = {
                "archive": archive,
                "sha256": sha256(source).hexdigest(),
                "viewport": [390, 884],
                "documentHeight": data["documentHeight"],
                "fonts": data["fonts"],
                "imageCount": data["imageCount"],
                "measuredElements": len(data["elements"]),
                "historicalCapture": frames[frame],
            }
            board = directory / "board.webp"
            board.write_bytes((ROOT / "reference" / f"{frame}.webp").read_bytes())
            historical = directory / "checkpoint-history.png"
            historical.write_bytes(
                (ROOT / "emulator" / f"{frames[frame]}.png").read_bytes()
            )
            current, comparisons = current_evidence(output, frame, frames[frame])
            fixture = ""
            if current and (output / current).is_file():
                manifest[frame]["currentCapture"] = current
                fixture = f'<figure><a href="{current}"><img loading="lazy" src="{current}" alt="Current Flutter fixture"></a><figcaption>Current Flutter fixture</figcaption></figure>'
            if not fixture:
                comparisons = ""
            phone = PIXEL_CAPTURES.get(frame)
            if phone and (output / phone).is_file():
                manifest[frame]["pixelCapture"] = phone
                fixture += f'<figure><a href="{phone}"><img loading="lazy" src="{phone}" alt="Pixel 10 capture"></a><figcaption>Pixel 10</figcaption></figure>'
                if frame == "v3_homepage_final":
                    comparisons += (
                        ' · <a href="pixel/full-home/full-home.png">Pixel full scroll</a>'
                        ' · <a href="pixel/home-hero-two.png">Prescription slide</a>'
                        ' · <a href="pixel/home-hero-three.png">Family slide</a>'
                    )
            cards.append(f'''<article id="{frame}"><h2>{escape(frame)}</h2><div class="row">
<figure><a href="{frame}/board.webp"><img loading="lazy" src="{frame}/board.webp" alt="Stitch board"></a><figcaption>Original board</figcaption></figure>
<figure><a href="{frame}/browser-full.png"><img loading="lazy" src="{frame}/browser.png" alt="HTML at 390 × 884"></a><figcaption>HTML · full-page link</figcaption></figure>
<figure><a href="{frame}/checkpoint-history.png"><img loading="lazy" src="{frame}/checkpoint-history.png" alt="Historical Android capture"></a><figcaption>Historical Android capture</figcaption></figure>{fixture}</div>
<p><a href="{frame}/css.json">Computed CSS and asset URLs</a>{" · " + comparisons if comparisons else ""}</p></article>''')
            print(frame, data["documentHeight"], len(data["elements"]), flush=True)

    (output / "manifest.json").write_text(
        json.dumps(manifest, indent=2), encoding="utf-8"
    )
    (output / "index.html").write_text(
        """<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1"><title>Darmalton Stitch audit</title>
<style>body{margin:24px auto;padding:0 16px;max-width:1400px;background:#faf7f2;color:#181715;font:16px system-ui}
main{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,530px),1fr));gap:16px}article{padding:12px;background:#fff;border:1px solid #e7e2d9;border-radius:12px}
.row{display:grid;grid-template-columns:repeat(auto-fit,minmax(105px,1fr));gap:8px}figure{margin:0}img{width:100%;height:350px;object-fit:contain;object-position:top}
h2,figcaption{font-size:14px}a{color:#a84629}</style><h1>Darmalton Stitch audit</h1>
<p>41 original boards, raw HTML renders and historical Android captures. The supplied boards show the reference photography. Raw HTML screenshots omit hosted images. Raw overlays reflect differences in fixture content and asset availability. The homepage has separate normalized comparisons.</p>
<main>"""
        + "\n".join(cards)
        + "</main></html>",
        encoding="utf-8",
    )
    print(
        "Rendered frames by archive:",
        dict(Counter(item["archive"] for item in manifest.values())),
    )


if __name__ == "__main__":
    main()
