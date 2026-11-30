from django.conf import settings
from django.db import models

from inventory.models import Materiel


class Emprunt(models.Model):

    class Statut(models.TextChoices):
        PLANIFIE = "planifie", "Planifié"
        EN_COURS = "en_cours", "En cours"
        EN_RETARD = "en_retard", "En retard"
        RETOURNE = "retourne", "Retourné"
        ANNULE = "annule", "Annulé"

    # =========================================================
    # MATÉRIEL
    # =========================================================

    materiel = models.ForeignKey(
        Materiel,
        on_delete=models.PROTECT,
        related_name="emprunts",
    )

    # =========================================================
    # UTILISATEUR QUI ENREGISTRE / GÈRE L'EMPRUNT
    # =========================================================

    utilisateur = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.PROTECT,
        related_name="emprunts",
    )

    # =========================================================
    # PERSONNE QUI EMPRUNTE RÉELLEMENT LE MATÉRIEL
    # =========================================================
    # null=True permet de migrer les anciens emprunts existants.
    # Le serializer imposera ce champ pour les nouveaux emprunts.

    nom_emprunteur = models.CharField(
        max_length=150,
        null=True,
        blank=True,
    )

    # =========================================================
    # INFORMATIONS DE L'EMPRUNT
    # =========================================================

    motif = models.CharField(
        max_length=200,
        blank=True,
    )

    date_depart_prevue = models.DateTimeField()

    date_retour_prevue = models.DateTimeField()

    # =========================================================
    # DATES RÉELLES
    # =========================================================

    date_depart_reelle = models.DateTimeField(
        null=True,
        blank=True,
    )

    date_retour_reelle = models.DateTimeField(
        null=True,
        blank=True,
    )

    # =========================================================
    # MONTANT
    # =========================================================

    montant = models.DecimalField(
        max_digits=12,
        decimal_places=2,
        null=True,
        blank=True,
    )

    # =========================================================
    # STATUT
    # =========================================================

    statut = models.CharField(
        max_length=10,
        choices=Statut.choices,
        default=Statut.PLANIFIE,
    )

    # =========================================================
    # NOTES
    # =========================================================

    notes = models.TextField(
        blank=True,
    )

    # =========================================================
    # UTILISATEUR QUI A CRÉÉ L'EMPRUNT
    # =========================================================

    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.PROTECT,
        related_name="emprunts_crees",
        null=True,
        blank=True,
    )

    # =========================================================
    # DATE DE CRÉATION
    # =========================================================

    created = models.DateTimeField(
        auto_now_add=True,
    )

    # =========================================================
    # META
    # =========================================================

    class Meta:
        ordering = ["-date_depart_prevue"]

    # =========================================================
    # AFFICHAGE
    # =========================================================

    def __str__(self):
        return (
            f"{self.materiel} → "
            f"{self.nom_emprunteur or 'Emprunteur non renseigné'}"
        )