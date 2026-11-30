from django.conf import settings
from django.db import models

from inventory.models import Materiel
from projet.models import Projet


class Reservation(models.Model):

    # =========================================================
    # STATUT
    # =========================================================

    class Statut(models.TextChoices):

        RESERVEE = (
            "reservee",
            "Réservée",
        )

        SORTIE = (
            "sortie",
            "Sortie",
        )

        RETOURNEE = (
            "retournee",
            "Retournée",
        )

        ANNULEE = (
            "annulee",
            "Annulée",
        )

    # =========================================================
    # MATÉRIEL
    # =========================================================

    materiel = models.ForeignKey(
        Materiel,
        on_delete=models.CASCADE,
        related_name="reservations",
    )

    # =========================================================
    # PROJET
    # =========================================================

    projet = models.ForeignKey(
        Projet,
        on_delete=models.CASCADE,
        related_name="reservations",
    )

    # =========================================================
    # UTILISATEUR
    # =========================================================

    utilisateur = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.PROTECT,
        related_name="reservations",
    )

    # =========================================================
    # DATES PRÉVUES
    # =========================================================

    date_sortie_prevue = models.DateTimeField()

    date_retour_prevue = models.DateTimeField()

    # =========================================================
    # DATES RÉELLES
    # =========================================================

    date_sortie_reelle = models.DateTimeField(
        null=True,
        blank=True,
    )

    date_retour_reelle = models.DateTimeField(
        null=True,
        blank=True,
    )

    # =========================================================
    # STATUT
    # =========================================================

    statut = models.CharField(
        max_length=10,
        choices=Statut.choices,
        default=Statut.RESERVEE,
    )

    # =========================================================
    # NOTES
    # =========================================================

    notes = models.TextField(
        blank=True,
    )

    # =========================================================
    # META
    # =========================================================

    class Meta:

        ordering = [
            "-date_sortie_prevue",
            "-id",
        ]

        permissions = [
            (
                "sortie_materiel",
                "Peut effectuer la sortie du matériel",
            ),
            (
                "entree_materiel",
                "Peut effectuer l'entrée du matériel",
            ),
            (
                "gerer_reservation",
                "Peut gérer les réservations",
            ),
        ]

    # =========================================================
    # STRING
    # =========================================================

    def __str__(self):

        return (
            f"{self.materiel} → "
            f"{self.projet}"
        )


# =============================================================
# CONTRÔLE
# =============================================================

class Controle(models.Model):

    class Type(models.TextChoices):

        SORTIE = (
            "sortie",
            "Contrôle sortie",
        )

        ENTREE = (
            "entree",
            "Contrôle entrée",
        )

    class Statut(models.TextChoices):

        EN_COURS = (
            "en_cours",
            "En cours",
        )

        VALIDE = (
            "valide",
            "Validé",
        )

        INCOMPLET = (
            "incomplet",
            "Incomplet",
        )

        ANOMALIE = (
            "anomalie",
            "Anomalie",
        )

    # =========================================================
    # RÉSERVATION
    # =========================================================

    reservation = models.ForeignKey(
        Reservation,
        on_delete=models.CASCADE,
        related_name="controles",
    )

    # =========================================================
    # TYPE
    # =========================================================

    type = models.CharField(
        max_length=10,
        choices=Type.choices,
    )

    # =========================================================
    # STATUT
    # =========================================================

    statut = models.CharField(
        max_length=10,
        choices=Statut.choices,
        default=Statut.EN_COURS,
    )

    # =========================================================
    # CONTRÔLEUR
    # =========================================================

    controleur = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.PROTECT,
        related_name="controles_materiel",
    )

    # =========================================================
    # DATE
    # =========================================================

    date_controle = models.DateTimeField(
        auto_now=True,
    )

    # =========================================================
    # MATÉRIEL PARENT
    # =========================================================

    materiel_present = models.BooleanField(
        null=True,
        blank=True,
    )

    etat_materiel = models.CharField(
        max_length=10,
        choices=Materiel.Etat.choices,
        null=True,
        blank=True,
    )

    # =========================================================
    # OBSERVATION
    # =========================================================

    observation = models.TextField(
        blank=True,
    )

    # =========================================================
    # META
    # =========================================================

    class Meta:

        ordering = [
            "-date_controle",
            "-id",
        ]

        constraints = [
            models.UniqueConstraint(
                fields=[
                    "reservation",
                    "type",
                ],
                name="unique_controle_reservation_type",
            ),
        ]

    # =========================================================
    # STRING
    # =========================================================

    def __str__(self):

        return (
            f"{self.get_type_display()} - "
            f"{self.reservation.materiel.nom} - "
            f"{self.get_statut_display()}"
        )


# =============================================================
# CONTRÔLE DES ÉQUIPEMENTS / ACCESSOIRES
# =============================================================

class ControleEquipement(models.Model):

    # =========================================================
    # CONTRÔLE
    # =========================================================

    controle = models.ForeignKey(
        Controle,
        on_delete=models.CASCADE,
        related_name="equipements",
    )

    # =========================================================
    # MATÉRIEL ENFANT
    # =========================================================

    materiel = models.ForeignKey(
        Materiel,
        on_delete=models.PROTECT,
        related_name="controles_equipement",
    )

    # =========================================================
    # PRÉSENCE
    # =========================================================

    presente = models.BooleanField(
        null=True,
        blank=True,
    )

    # =========================================================
    # ÉTAT
    # =========================================================

    etat = models.CharField(
        max_length=10,
        choices=Materiel.Etat.choices,
        null=True,
        blank=True,
    )

    # =========================================================
    # OBSERVATION
    # =========================================================

    observation = models.TextField(
        blank=True,
    )

    # =========================================================
    # META
    # =========================================================

    class Meta:

        ordering = [
            "materiel__nom",
            "id",
        ]

        constraints = [
            models.UniqueConstraint(
                fields=[
                    "controle",
                    "materiel",
                ],
                name="unique_controle_equipement",
            ),
        ]

    # =========================================================
    # STRING
    # =========================================================

    def __str__(self):

        return (
            f"{self.materiel.nom} - "
            f"{self.controle}"
        )