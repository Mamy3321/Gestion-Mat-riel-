from django.contrib import admin
from .models import Reservation


@admin.register(Reservation)
class ReservationAdmin(admin.ModelAdmin):
    list_display = (
        "materiel",
        "projet",
        "utilisateur",
        "date_sortie_prevue",
        "date_retour_prevue",
        "statut",
    )

    list_filter = (
        "statut",
        "projet",
    )

    search_fields = (
        "materiel__nom",
        "materiel__qr_code",
        "projet__nom",
        "utilisateur__username",
        "utilisateur__email",
    )

    ordering = ("-date_sortie_prevue",)