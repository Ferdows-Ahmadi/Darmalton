from django.conf import settings
from django.conf.urls.static import static
from django.contrib import admin
from django.urls import include, path
from drf_spectacular.views import SpectacularAPIView, SpectacularSwaggerView

from accounts.favorites import FavoritesView
from accounts.web_actions import account_action_page, android_association, apple_association
from operations.desk import Today, Workspace
from pharmacy.health import HealthView

urlpatterns = [
    path(".well-known/assetlinks.json", android_association),
    path(".well-known/apple-app-site-association", apple_association),
    path("account/action", account_action_page, name="account-action-page"),
    path("api/v1/accounts/favorites/", FavoritesView.as_view(), name="account-favorites"),
    path("admin/", admin.site.urls),
    path("api/v1/health/", HealthView.as_view(), name="health"),
    path("api/schema/", SpectacularAPIView.as_view(), name="schema"),
    path("api/docs/", SpectacularSwaggerView.as_view(url_name="schema"), name="swagger-ui"),
    path("api/v1/auth/", include("accounts.urls")),
    path("api/v1/staff/access/", Workspace.as_view()),
    path("api/v1/staff/today/", Today.as_view()),
    path("api/v1/staff/products/", include("catalog.unified_urls")),
    path("api/v1/staff/counter/", include("operations.counter_urls")),
    path("api/v1/", include("catalog.urls")),
    path("api/v1/", include("payments.urls")),
    path("api/v1/", include("commerce.urls")),
    path("api/v1/", include("prescriptions.urls")),
    path("api/v1/", include("operations.urls")),
    path("api/v1/staff/", include("operations.console")),
    path("api/v1/", include("operations.tracking_urls")),
    path("api/v1/", include("care.urls")),
    path("api/v1/", include("cms.urls")),
]

if settings.DEBUG:
    urlpatterns += static(settings.MEDIA_URL, document_root=settings.MEDIA_ROOT)
