from .models import Notification


# ============================================================
# NOTIFICATION RETARD
# ============================================================

def create_late_notification(
    emprunt,
):
    """
    Crée une notification unique lorsqu'un emprunt
    devient en retard.
    """

    if not emprunt.utilisateur:
        return None

    cle = (
        f"emprunt-retard-{emprunt.id}"
    )

    notification, created = (
        Notification.objects.get_or_create(
            utilisateur=emprunt.utilisateur,
            cle=cle,
            defaults={
                "titre": "Emprunt en retard",
                "message": (
                    f"L'emprunt du matériel "
                    f"{emprunt.materiel.nom} "
                    f"est en retard."
                ),
            },
        )
    )

    return notification