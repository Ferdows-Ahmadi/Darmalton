"""Render the original approved home in Edge and extract its computed geometry."""

import argparse
from base64 import b64encode
from urllib.parse import urlsplit
from hashlib import sha256
import json
from pathlib import Path
from zipfile import ZipFile
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "tmp/stitch-home"
MOBILE = ROOT / "mobile/assets/stitch"
SRC = "darmalton_signature_terracotta_v3_homepage_final/code.html"
ZIP = Path.home() / "Downloads/stitch_darmalton_digital_pharmacy_ui.zip"
SELECTORS = {
    "header": "header",
    "wordmark": "header img",
    "search": "form[role=search]",
    "hero": "main > section:nth-child(1)",
    "hero-title": "#hero-track h1",
    "hero-button": "#hero-track a",
    "hero-indicators": ".hero-dot",
    "categories": "main > section:nth-child(2) > div:first-child",
    "category-circle": "main > section:nth-child(2) a > div",
    "shortcuts": "main > section:nth-child(2) > div:nth-child(2)",
    "featured": "main > section:nth-child(3)",
    "featured-stage": "main > section:nth-child(3) article > div:first-child",
    "popular": "main > section:nth-child(4)",
    "popular-stage": "main > section:nth-child(4) article > div:first-child",
    "prescription": "main > section:nth-child(5)",
    "wellness": "main > section:nth-child(6)",
    "family": "main > section:nth-child(7)",
    "economy": "main > section:nth-child(8)",
    "economy-stage": "main > section:nth-child(8) article > div:first-child",
    "trust": "main > section:nth-child(9)",
    "navigation": "nav",
}


def uri(data, kind):
    return f"data:{kind};base64," + b64encode(data).decode()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-zip", type=Path, default=ZIP)
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    with ZipFile(args.source_zip) as z:
        html = z.read(next(n for n in z.namelist() if n.endswith(SRC)))
    source = OUT / "original.html"
    source.write_bytes(html)
    with sync_playwright() as pw:
        browser = pw.chromium.launch(
            channel="msedge", args=["--ignore-certificate-errors"]
        )
        page = browser.new_page(
            viewport={"width": 390, "height": 884},
            device_scale_factor=3,
            reduced_motion="reduce",
        )

        def route(r):
            u = r.request.url
            p = OUT / (sha256(u.encode()).hexdigest()[:8] + ".bin")
            if u.startswith("https://cdn.tailwindcss.com") and not p.exists():
                p = OUT / "5bff49eb.bin"
            if p.exists() and u.startswith("https://cdn.tailwindcss.com"):
                r.fulfill(path=p, content_type="application/javascript")
            elif "lh3.googleusercontent.com" in u:
                if p.exists():
                    r.fulfill(path=p, content_type="image/png")
                else:
                    r.abort()
            elif (
                urlsplit(u).hostname
                in {"cdn.tailwindcss.com", "fonts.googleapis.com", "fonts.gstatic.com"}
                or u == source.as_uri()
            ):
                r.continue_()
            else:
                r.abort()

        page.route("**/*", route)
        page.goto(source.as_uri(), wait_until="domcontentloaded")
        page.evaluate(
            "Promise.race([document.fonts.ready, new Promise(r=>setTimeout(r,7000))])"
        )
        page.wait_for_function(
            "getComputedStyle(document.body).backgroundColor==='rgb(250, 247, 242)'"
        )
        info = page.evaluate(
            """selectors=>Object.fromEntries(Object.entries(selectors).map(([k,sel])=>{
          const e=document.querySelector(sel), r=e.getBoundingClientRect(), c=getComputedStyle(e);
          const keys=['fontFamily','fontSize','lineHeight','fontWeight','color','backgroundColor','padding','margin','gap','borderRadius','border','boxShadow','objectFit','objectPosition','gridTemplateColumns','aspectRatio','opacity'];
          return [k,{x:r.x,y:r.y,w:r.width,h:r.height,...Object.fromEntries(keys.map(k=>[k,c[k]]))}];
        }))""",
            SELECTORS,
        )
        (OUT / "reference-metrics.json").write_text(
            json.dumps(info, ensure_ascii=False, indent=2), encoding="utf8"
        )
        page.screenshot(path=OUT / "stitch-original-390x884.png", animations="disabled")
        page.set_viewport_size({"width": 390, "height": 1800})
        page.screenshot(path=OUT / "stitch-original-full.png", animations="disabled")
        page.set_viewport_size({"width": 390, "height": 884})
        # Render a second, explicitly normalized reference sharing available artwork with Flutter.
        paths = [
            "wordmark",
            "home-care",
            "home-prescription",
            "home-family",
            "cat-medicines",
            "cat-vitamins",
            "cat-skin",
            "cat-baby",
            "cat-equipment",
            "cat-hygiene",
            "cat-first-aid",
            "cat-oral",
        ]
        substitutions = [
            uri((MOBILE / (k + ".webp")).read_bytes(), "image/webp") for k in paths
        ]
        page.evaluate(
            """async ([images,family])=>{
          [...document.querySelectorAll('header img,#hero-track img,main > section:nth-child(2) img')].forEach((e,i)=>e.src=images[i]);
          document.querySelector('main > section:nth-child(7) img').src=family;
          document.querySelectorAll('article img').forEach(e=>e.style.visibility='hidden');
          await Promise.all([...document.images].filter(e=>e.style.visibility!=='hidden').map(e=>e.decode().catch(()=>{})));
        }""",
            [
                substitutions,
                uri((MOBILE / "family-banner.webp").read_bytes(), "image/webp"),
            ],
        )
        fixture = page.evaluate("""()=>[3,4,6,8].map(n=>[...document.querySelectorAll('main > section:nth-child('+n+') article')].map(a=>({
           name:a.querySelector('h3').textContent,
           price:[...a.querySelectorAll('span')].find(e=>e.textContent.endsWith(' افغانی')).textContent,
           rx:[...a.querySelectorAll('span')].some(e=>e.textContent==='نسخه‌ای')
        })))""")
        (OUT / "content.json").write_text(
            json.dumps(fixture, ensure_ascii=False, indent=2), encoding="utf8"
        )
        page.screenshot(
            path=OUT / "stitch-normalized-390x884.png", animations="disabled"
        )
        page.set_viewport_size({"width": 390, "height": 1800})
        page.screenshot(path=OUT / "stitch-normalized-full.png", animations="disabled")
        print("Original export SHA-256", sha256(html).hexdigest())
        print("Browser viewport 390 × 884, DPR 3")
        print(
            page.evaluate(
                "Object.fromEntries([...document.fonts].filter(x=>x.status==='loaded').map(x=>[x.family,x.status]))"
            )
        )
        browser.close()


if __name__ == "__main__":
    main()
