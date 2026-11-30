from django.contrib import admin
from .models import Notification


@admin.register(Notification)
class NotificationAdmin(admin.ModelAdmin):
    list_display = (
        "utilisateur",
        "titre",
        "lu",
        "created",
    )

    list_filter = (
        "lu",
    )

    search_fields = (
        "utilisateur__username",
        "utilisateur__email",
        "titre",
        "message",
        "cle",
    )

    ordering = ("-created",)