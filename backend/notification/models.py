from django.conf import settings
from django.db import models


class Notification(models.Model):

    utilisateur = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="notifications",
    )

    titre = models.CharField(
        max_length=150
    )

    message = models.TextField(
        blank=True
    )

    lu = models.BooleanField(
        default=False
    )

    cle = models.CharField(
        max_length=120,
        blank=True,
        db_index=True,
    )

    created = models.DateTimeField(
        auto_now_add=True
    )

    class Meta:
        ordering = ["-created"]