from django.db.models import Count, Q


# ============================================================
# STATISTIQUES DASHBOARD
# ============================================================

def get_dashboard_stats():
    """
    Retourne les statistiques principales du dashboard.
    """

    from inventory.models import Materiel
    from projet.models import Projet
    from reservation.models import Reservation
    from emprunt.models import Emprunt

    # --------------------------------------------------------
    # MATÉRIEL
    # --------------------------------------------------------

    materiels = Materiel.objects.filter(
        kit_parent__isnull=True
    )

    materiels_stats = materiels.aggregate(
        total=Count("id"),

        disponibles=Count(
            "id",
            filter=Q(
                statut=Materiel.Statut.DISPO
            ),
        ),

        tournage=Count(
            "id",
            filter=Q(
                statut=Materiel.Statut.TOURNAGE
            ),
        ),

        empruntes=Count(
            "id",
            filter=Q(
                statut=Materiel.Statut.EMPRUNTE
            ),
        ),

        maintenance=Count(
            "id",
            filter=Q(
                statut=Materiel.Statut.MAINTENANCE
            ),
        ),

        hors_service=Count(
            "id",
            filter=Q(
                statut=Materiel.Statut.HORS_SERVICE
            ),
        ),
    )

    # --------------------------------------------------------
    # PROJETS
    # --------------------------------------------------------

    projets_stats = Projet.objects.aggregate(
        total=Count("id"),

        preparation=Count(
            "id",
            filter=Q(
                statut=Projet.Statut.PREPARATION
            ),
        ),

        en_cours=Count(
            "id",
            filter=Q(
                statut=Projet.Statut.EN_COURS
            ),
        ),

        termines=Count(
            "id",
            filter=Q(
                statut=Projet.Statut.TERMINE
            ),
        ),

        annules=Count(
            "id",
            filter=Q(
                statut=Projet.Statut.ANNULE
            ),
        ),
    )

    # --------------------------------------------------------
    # RÉSERVATIONS
    # --------------------------------------------------------

    reservations_stats = Reservation.objects.aggregate(
        total=Count("id"),

        reservees=Count(
            "id",
            filter=Q(
                statut=Reservation.Statut.RESERVEE
            ),
        ),

        sorties=Count(
            "id",
            filter=Q(
                statut=Reservation.Statut.SORTIE
            ),
        ),

        retournees=Count(
            "id",
            filter=Q(
                statut=Reservation.Statut.RETOURNEE
            ),
        ),

        annulees=Count(
            "id",
            filter=Q(
                statut=Reservation.Statut.ANNULEE
            ),
        ),
    )

    # --------------------------------------------------------
    # EMPRUNTS
    # --------------------------------------------------------

    emprunts_stats = Emprunt.objects.aggregate(
        total=Count("id"),

        planifies=Count(
            "id",
            filter=Q(
                statut=Emprunt.Statut.PLANIFIE
            ),
        ),

        en_cours=Count(
            "id",
            filter=Q(
                statut=Emprunt.Statut.EN_COURS
            ),
        ),

        en_retard=Count(
            "id",
            filter=Q(
                statut=Emprunt.Statut.EN_RETARD
            ),
        ),

        retournes=Count(
            "id",
            filter=Q(
                statut=Emprunt.Statut.RETOURNE
            ),
        ),

        annules=Count(
            "id",
            filter=Q(
                statut=Emprunt.Statut.ANNULE
            ),
        ),
    )

    # --------------------------------------------------------
    # RÉSULTAT
    # --------------------------------------------------------

    return {
        "materiels": materiels_stats,
        "projets": projets_stats,
        "reservations": reservations_stats,
        "emprunts": emprunts_stats,
    }


# ============================================================
# SYNCHRONISATION GLOBALE
# ============================================================

def synchronize_all():
    """
    Lance la synchronisation globale du système.

    Ordre :

    1. Projets
    2. Emprunts
    3. Matériels
    """

    from projet.services import update_project_statuses
    from emprunt.services import update_emprunts
    from inventory.services import update_material_status

    # --------------------------------------------------------
    # 1. PROJETS
    # --------------------------------------------------------

    update_project_statuses()

    # --------------------------------------------------------
    # 2. EMPRUNTS
    # --------------------------------------------------------

    update_emprunts()

    # --------------------------------------------------------
    # 3. MATÉRIELS
    # --------------------------------------------------------

    update_material_status()