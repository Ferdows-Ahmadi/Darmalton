"""Exercise the Next customer registration, local email link and sign-in in an isolated browser.

Run with Playwright installed in the invoking Python, a system Chrome/Edge browser,
the project Django virtual environment and the website's installed Node packages.
No external mail, production credentials or customer inventory are used.
"""

import email
import json
import os
import shutil
import socket
import subprocess
import time
import urllib.request
from contextlib import ExitStack
from email import policy
from pathlib import Path
from tempfile import TemporaryDirectory
from uuid import uuid4

from playwright.sync_api import sync_playwright


def port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


def ready(url):
    for _ in range(180):
        try:
            urllib.request.urlopen(url, timeout=5).close()
            return
        except OSError:
            time.sleep(0.4)
    raise RuntimeError("Local QA server did not become ready.")


def verify():
    root = Path(__file__).resolve().parents[1]
    api_port, web_port = port(), port()
    api = f"http://127.0.0.1:{api_port}"
    web = f"http://127.0.0.1:{web_port}"
    venv = root / ".venv" / ("Scripts/python.exe" if os.name == "nt" else "bin/python")
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)

    with (
        TemporaryDirectory(prefix="darmalton-identity-") as directory,
        ExitStack() as cleanup,
    ):
        temp = Path(directory)
        (temp / "mail").mkdir()
        db = temp / "identity.sqlite3"
        db_url = "sqlite:///" + db.as_posix()
        env = dict(
            os.environ,
            DATABASE_URL=db_url,
            DJANGO_USE_SQLITE="false",
            DJANGO_SECRET_KEY="local-disposable-identity-qa-" + uuid4().hex,
            DJANGO_PRODUCTION="false",
            DJANGO_DEBUG="false",
            DJANGO_EMAIL_BACKEND="django.core.mail.backends.filebased.EmailBackend",
            DJANGO_EMAIL_FILE_PATH=str(temp / "mail"),
            DARMALTON_ACCOUNT_LINK_URL=api + "/account/action",
            DARMALTON_ACCOUNT_LOGIN_URL=web + "/login",
            DJANGO_ALLOWED_HOSTS="localhost,127.0.0.1",
            NEXT_TELEMETRY_DISABLED="1",
            API_INTERNAL_URL=api + "/api/v1",
            NEXT_DIST_DIR=".next",
            GOOGLE_CLIENT_ID="",
            GOOGLE_CLIENT_SECRET="",
        )
        args = [str(venv), str(root / "backend/manage.py")]
        subprocess.run(
            args
            + [
                "shell",
                "-c",
                "from pathlib import Path; from django.conf import settings;"
                f"assert Path(settings.DATABASES['default']['NAME']).resolve()==Path({str(db)!r}).resolve()",
            ],
            cwd=root,
            env=env,
            creationflags=flags,
            check=True,
            stdout=subprocess.DEVNULL,
        )
        subprocess.run(
            args + ["migrate", "--noinput", "--verbosity=0"],
            env=env,
            creationflags=flags,
            check=True,
            stdout=subprocess.DEVNULL,
        )
        site = temp / "website"
        site.mkdir()
        for name in ["app", "components", "lib"]:
            shutil.copytree(root / "website" / name, site / name)
        for name in [
            "package.json",
            "next.config.ts",
            "tsconfig.json",
            "next-env.d.ts",
            "middleware.ts",
        ]:
            shutil.copy(root / "website" / name, site / name)
        # A temporary directory junction lets the isolated Next workspace reuse
        # the installed dependencies without copying, installing or modifying them.
        for name in ["node_modules", "public"]:
            target = root / "website" / name
            if os.name == "nt":
                subprocess.run(
                    ["cmd", "/c", "mklink", "/J", str(site / name), str(target)],
                    check=True,
                    creationflags=flags,
                    stdout=subprocess.DEVNULL,
                )
            else:
                os.symlink(target, site / name, target_is_directory=True)

        def launch(command, cwd):
            process = subprocess.Popen(
                command,
                env=env,
                creationflags=flags,
                cwd=cwd,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )

            def stop():
                if process.poll() is None:
                    if os.name == "nt":
                        subprocess.run(
                            ["taskkill", "/PID", str(process.pid), "/T", "/F"],
                            creationflags=flags,
                            capture_output=True,
                        )
                    else:
                        process.terminate()
                    process.wait(timeout=20)

            cleanup.callback(stop)

        launch(args + ["runserver", "--noreload", f"127.0.0.1:{api_port}"], root)
        launch(
            [
                shutil.which("node"),
                str(site / "node_modules/next/dist/bin/next"),
                "dev",
                "--hostname",
                "127.0.0.1",
                "-p",
                str(web_port),
            ],
            site,
        )
        ready(api + "/account/action")
        ready(web + "/register")
        with sync_playwright() as pw:
            browser = pw.chromium.launch(
                channel=os.getenv("QA_BROWSER_CHANNEL", "chrome"), headless=True
            )
            ctx = browser.new_context(viewport={"width": 1000, "height": 860})
            page = ctx.new_page()
            page.goto(web + "/register", wait_until="networkidle")
            address = "identity-" + uuid4().hex + "@example.test"
            secret = "QA-Only-Strong-Password!" + uuid4().hex[:6]
            for name, value in {
                "first_name": "QA",
                "last_name": "Customer",
                "email": address,
                "password": secret,
            }.items():
                page.locator(f'[name="{name}"]').fill(value)
            with page.expect_response(
                lambda r: r.url.endswith("/api/auth/register")
            ) as signup:
                page.locator("form.auth-card button.primary").click()
            assert signup.value.status == 201 and signup.value.json().get(
                "verification_required"
            )
            assert not any(
                "refresh" in c["name"] or "access" in c["name"] for c in ctx.cookies()
            )
            page.locator("form.auth-card [role=alert]").wait_for()
            message = email.message_from_bytes(
                next((temp / "mail").glob("*.log")).read_bytes(), policy=policy.default
            )
            assert message["To"] == address
            url = next(
                line
                for line in message.get_body().get_content().splitlines()
                if line.startswith(api)
            )
            page.goto(url)
            with page.expect_response(
                lambda r: r.url.endswith("/auth/email/confirm/")
            ) as verified:
                page.locator("#submit").click()
            assert verified.value.status == 204
            assert page.evaluate("location.hash") == ""
            page.locator("a[href$='/login']").click()
            page.wait_for_url(web + "/login")
            page.locator("input[name=email]").fill(address)
            page.locator("input[name=password]").fill(secret)
            with page.expect_response(
                lambda r: r.url.endswith("/api/auth/login")
            ) as login:
                page.locator("form.auth-card button.primary").click()
            assert (
                login.value.status == 200
                and login.value.json()["user"]["email"] == address
            )
            assert any(c["httpOnly"] and "refresh" in c["name"] for c in ctx.cookies())
            browser.close()
            print(
                json.dumps(
                    {
                        "registration": 201,
                        "tokens_before_verification": False,
                        "browser_confirmation": 204,
                        "login": 200,
                        "session_cookie": "HTTP-only",
                    }
                )
            )


if __name__ == "__main__":
    verify()
