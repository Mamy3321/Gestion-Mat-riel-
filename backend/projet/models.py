from django.conf import settings
from django.db import models


class Projet(models.Model):

    class Statut(models.TextChoices):
        PREPARATION = "preparation", "En préparation"
        EN_COURS = "en_cours", "En cours"
        TERMINE = "termine", "Terminé"
        ANNULE = "annule", "Annulé"

    nom = models.CharField(
        max_length=150
    )

    date_debut = models.DateTimeField()

    date_fin = models.DateTimeField()

    lieu = models.CharField(
        max_length=150,
        blank=True,
    )

    responsable = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.PROTECT,
        related_name="projets_geres",
    )

    equipe = models.ManyToManyField(
        settings.AUTH_USER_MODEL,
        blank=True,
        related_name="projets",
    )

    statut = models.CharField(
        max_length=15,
        choices=Statut.choices,
        default=Statut.PREPARATION,
    )

    class Meta:
        ordering = ["-date_debut"]

        permissions = [
            (
                "gerer_equipe_projet",
                "Peut gérer l'équipe d'un projet",
            ),
        ]

    def __str__(self):
        return self.nom