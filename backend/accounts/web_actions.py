from urllib.parse import urlsplit

from django.conf import settings
from django.shortcuts import render
from django.views.decorators.cache import never_cache
from django.views.decorators.http import require_GET


@never_cache
@require_GET
def account_action_page(request):
    # The link secret is in the fragment, never in the HTTP request or access log.
    url = settings.ACCOUNT_LOGIN_URL
    parsed = urlsplit(url)
    valid = parsed.scheme == "https" or (
        not settings.PRODUCTION
        and parsed.scheme == "http"
        and parsed.hostname in {"127.0.0.1", "localhost"}
    )
    response = render(
        request, "accounts/action.html", {"login_url": url if valid and parsed.hostname else ""}
    )
    response["Referrer-Policy"] = "no-referrer"
    response["Content-Security-Policy"] = (
        "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; "
        "connect-src 'self'; form-action 'none'; frame-ancestors 'none'; base-uri 'none'"
    )
    return response


@require_GET
def android_association(request):
    from django.http import JsonResponse

    fingerprints = settings.ANDROID_LINK_FINGERPRINTS
    payload = (
        [
            {
                "relation": ["delegate_permission/common.handle_all_urls"],
                "target": {
                    "namespace": "android_app",
                    "package_name": settings.ANDROID_LINK_PACKAGE,
                    "sha256_cert_fingerprints": fingerprints,
                },
            }
        ]
        if fingerprints
        else []
    )
    return JsonResponse(payload, safe=False)


@require_GET
def apple_association(request):
    from django.http import JsonResponse

    details = (
        [{"appIDs": [settings.APPLE_LINK_APP_ID], "components": [{"/": "/account/action"}]}]
        if settings.APPLE_LINK_APP_ID
        else []
    )
    return JsonResponse({"applinks": {"details": details}})
