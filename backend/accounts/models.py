from django.contrib.auth.models import (
    AbstractUser,
    Permission,
)
from django.db import models


class User(AbstractUser):

    class Role(models.TextChoices):
        ADMIN = "admin", "Admin"
        EQUIPE = "equipe", "Équipe"
        UTILISATEUR = "utilisateur", "Utilisateur simple"

    class ValidationStatus(models.TextChoices):
        PENDING = "pending", "En attente"
        APPROVED = "approved", "Validé"
        REJECTED = "rejected", "Refusé"

    role = models.CharField(
        max_length=20,
        choices=Role.choices,
        default=Role.UTILISATEUR,
    )

    validation_status = models.CharField(
        max_length=20,
        choices=ValidationStatus.choices,
        default=ValidationStatus.PENDING,
    )

    photo = models.ImageField(
        upload_to="profiles/",
        null=True,
        blank=True,
    )

    def __str__(self):
        return (
            self.get_full_name()
            or self.username
        )


# ============================================================
# OVERRIDE DES PERMISSIONS D'UN UTILISATEUR
# ============================================================

class UserPermissionOverride(models.Model):

    user = models.ForeignKey(
        User,
        on_delete=models.CASCADE,
        related_name="permission_overrides",
    )

    permission = models.ForeignKey(
        Permission,
        on_delete=models.CASCADE,
        related_name="user_permission_overrides",
    )

    # True  = permission accordée
    # False = permission retirée
    granted = models.BooleanField(
        default=True
    )

    created_at = models.DateTimeField(
        auto_now_add=True
    )

    updated_at = models.DateTimeField(
        auto_now=True
    )

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=[
                    "user",
                    "permission",
                ],
                name=(
                    "unique_user_permission_override"
                ),
            )
        ]

    def __str__(self):

        state = (
            "grant"
            if self.granted
            else "deny"
        )

        return (
            f"{self.user.username} - "
            f"{self.permission.content_type.app_label}."
            f"{self.permission.codename} - "
            f"{state}"
        )