from django.contrib import admin
from .models import Projet


@admin.register(Projet)
class ProjetAdmin(admin.ModelAdmin):
    list_display = (
        "nom",
        "responsable",
        "date_debut",
        "date_fin",
        "statut",
    )

    list_filter = ("statut",)

    search_fields = (
        "nom",
        "lieu",
        "responsable__username",
        "responsable__email",
    )

    ordering = ("-date_debut",)