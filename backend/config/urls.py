from django.conf import settings
from django.conf.urls.static import static
from django.contrib import admin
from django.urls import include, path

from rest_framework.routers import DefaultRouter
from rest_framework_simplejwt.views import TokenRefreshView


# ============================================================
# ACCOUNTS
# ============================================================

from accounts.views import (
    LoginView,
    MeView,
    RegisterView,
    ProfileView,
    ChangePasswordView,
    ApproveUserView,
    RejectUserView,
    UserViewSet,
)


# ============================================================
# PROJET
# ============================================================

from projet.views import (
    ProjetViewSet,
)


# ============================================================
# RESERVATION
# ============================================================

from reservation.views import (
    ReservationViewSet,
)


# ============================================================
# EMPRUNT
# ============================================================

from emprunt.views import (
    EmpruntViewSet,
)


# ============================================================
# NOTIFICATION
# ============================================================

from notification.views import (
    NotificationViewSet,
)


# ============================================================
# DASHBOARD
# ============================================================

from dashboard.views import (
    DashboardView,
)


# ============================================================
# INVENTORY
# ============================================================

from inventory.views import (
    CategorieViewSet,
    MaintenanceViewSet,
    MaterielViewSet,
)


# ROUTES

router = DefaultRouter()
router.register("users", UserViewSet, basename="user")
router.register("categories", CategorieViewSet)
router.register("materiels", MaterielViewSet)
router.register("maintenances", MaintenanceViewSet)
router.register("projets", ProjetViewSet, basename="projet")
router.register("reservations", ReservationViewSet, basename="reservation")
router.register("emprunts", EmpruntViewSet, basename="emprunt")
router.register("notifications", NotificationViewSet, basename="notification")

#URLS

urlpatterns = [
    path("admin/", admin.site.urls),
    path("api/auth/login/", LoginView.as_view(), name="login"),
    path("api/auth/refresh/", TokenRefreshView.as_view(), name="token-refresh"),
    path("api/auth/me/", MeView.as_view(), name="me"),
    path("api/auth/register/", RegisterView.as_view(), name="register"),
    path("api/auth/profile/", ProfileView.as_view(), name="profile"),
    path("api/auth/change-password/", ChangePasswordView.as_view(), name="change-password"),
    path("api/users/<int:pk>/approve/", ApproveUserView.as_view(), name="approve-user"),
    path("api/users/<int:pk>/reject/", RejectUserView.as_view(), name="reject-user"),
    path("api/dashboard/", DashboardView.as_view(), name="dashboard"),
    path("api/", include(router.urls)),
]


# ============================================================
# MEDIA
# ============================================================

urlpatterns += static(
    settings.MEDIA_URL,
    document_root=settings.MEDIA_ROOT,
)