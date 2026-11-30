"""
Rappels de retour, alertes de retard et maintenance préventive.

À planifier (cron / Planificateur de tâches Windows), par exemple
toutes les heures :

    python manage.py send_reminders
"""

from datetime import timedelta

from django.core.management.base import BaseCommand
from django.utils import timezone

from accounts.models import User
from inventory.models import Materiel
from notification.models import Notification
from reservation.models import Reservation


def notifier(user, titre, message, cle):
    """
    Crée une notification uniquement si elle n'existe pas déjà.

    La clé `cle` permet d'éviter les doublons lors des exécutions
    répétées de la commande.
    """
    _, created = Notification.objects.get_or_create(
        utilisateur=user,
        cle=cle,
        defaults={
            "titre": titre,
            "message": message,
        },
    )

    return created


class Command(BaseCommand):
    help = (
        "Génère les notifications de rappel, de retard "
        "et de maintenance préventive."
    )

    def handle(self, *args, **opts):
        now = timezone.now()
        notifications_creees = 0

        # ====================================================
        # ADMINISTRATEURS
        # ====================================================

        admins = list(
            User.objects.filter(
                role=User.Role.ADMIN,
                is_active=True,
            )
        )

        # ====================================================
        # RETOURS DE MATÉRIEL
        # ====================================================

        sorties = (
            Reservation.objects
            .filter(
                statut=Reservation.Statut.SORTIE,
            )
            .select_related(
                "materiel",
                "projet",
                "utilisateur",
            )
        )

        for reservation in sorties:
            # ------------------------------------------------
            # Vérification de la date de retour
            # ------------------------------------------------

            if reservation.date_retour_prevue < now:

                utilisateurs_a_notifier = {
                    reservation.utilisateur,
                    *admins,
                }

                for user in utilisateurs_a_notifier:
                    if user is None:
                        continue

                    notifications_creees += int(
                        notifier(
                            user,
                            "Retard de retour",
                            (
                                f"{reservation.materiel.nom} "
                                f"({reservation.projet.nom}) "
                                "aurait dû être rendu."
                            ),
                            f"retard-{reservation.pk}-{user.pk}",
                        )
                    )

            # ------------------------------------------------
            # Retour prévu dans moins de 24 heures
            # ------------------------------------------------

            elif reservation.date_retour_prevue < (
                now + timedelta(hours=24)
            ):
                if reservation.utilisateur is not None:
                    notifications_creees += int(
                        notifier(
                            reservation.utilisateur,
                            "Retour à prévoir",
                            (
                                f"{reservation.materiel.nom} doit être "
                                f"rendu bientôt ({reservation.projet.nom})."
                            ),
                            f"rappel-{reservation.pk}",
                        )
                    )

        # ====================================================
        # MAINTENANCE PRÉVENTIVE
        # ====================================================

        materiels = Materiel.objects.filter(
            cycles_max__isnull=False,
        )

        for materiel in materiels:
            if (
                materiel.cycles_max
                and materiel.cycles >= 0.9 * materiel.cycles_max
            ):
                for admin in admins:
                    notifications_creees += int(
                        notifier(
                            admin,
                            "Maintenance préventive",
                            (
                                f"{materiel.nom} : "
                                f"{materiel.cycles}/"
                                f"{materiel.cycles_max} cycles."
                            ),
                            (
                                f"cycles-{materiel.pk}-"
                                f"{materiel.cycles_max}-"
                                f"{admin.pk}"
                            ),
                        )
                    )

        # ====================================================
        # RESULTAT
        # ====================================================

        self.stdout.write(
            self.style.SUCCESS(
                f"{notifications_creees} notification(s) créée(s)."
            )
        )