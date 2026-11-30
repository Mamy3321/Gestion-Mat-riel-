from django.contrib import admin
from .models import Emprunt


@admin.register(Emprunt)
class EmpruntAdmin(admin.ModelAdmin):
    list_display = (
        "materiel",
        "utilisateur",
        "motif",
        "date_depart_prevue",
        "date_retour_prevue",
        "statut",
        "created",
    )

    list_filter = (
        "statut",
    )

    search_fields = (
        "materiel__nom",
        "materiel__qr_code",
        "utilisateur__username",
        "utilisateur__email",
        "motif",
    )

    ordering = ("-date_depart_prevue",)