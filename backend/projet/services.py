from reservation.models import Reservation

from .models import Projet


# ============================================================
# ÉTAT DES MATÉRIELS DU PROJET
# ============================================================

def _project_material_status(
    projet,
):
    reservations = (
        projet.reservations
        .exclude(
            statut=Reservation.Statut.ANNULEE
        )
    )

    total = reservations.count()

    if total == 0:

        return {
            "total": 0,
            "sortis": 0,
            "retournes": 0,
            "tous_sortis": False,
            "tous_retournes": False,
        }

    sortis = reservations.filter(
        statut__in=(
            Reservation.Statut.SORTIE,
            Reservation.Statut.RETOURNEE,
        )
    ).count()

    retournes = reservations.filter(
        statut=Reservation.Statut.RETOURNEE
    ).count()

    return {
        "total": total,
        "sortis": sortis,
        "retournes": retournes,
        "tous_sortis": (
            sortis == total
        ),
        "tous_retournes": (
            retournes == total
        ),
    }


# ============================================================
# CALCUL STATUT PROJET
# ============================================================

def calculate_project_status(
    projet,
):

    if (
        projet.statut
        == Projet.Statut.ANNULE
    ):

        return Projet.Statut.ANNULE

    materiels = _project_material_status(
        projet
    )

    total = materiels["total"]

    tous_sortis = (
        materiels["tous_sortis"]
    )

    tous_retournes = (
        materiels["tous_retournes"]
    )

    # --------------------------------------------------------
    # AUCUN MATÉRIEL
    # --------------------------------------------------------

    if total == 0:

        return Projet.Statut.PREPARATION

    # --------------------------------------------------------
    # TOUT EST RETOURNÉ
    # --------------------------------------------------------

    if tous_retournes:

        return Projet.Statut.TERMINE

    # --------------------------------------------------------
    # TOUT EST SORTI
    # --------------------------------------------------------

    if tous_sortis:

        return Projet.Statut.EN_COURS

    # --------------------------------------------------------
    # IL RESTE AU MOINS UN MATÉRIEL À SORTIR
    # --------------------------------------------------------

    return Projet.Statut.PREPARATION


# ============================================================
# SYNCHRONISATION D'UN PROJET
# ============================================================

def update_project_status(
    projet,
):
    """
    Recalcule uniquement le projet fourni.
    """

    projet.refresh_from_db(
        fields=[
            "statut",
        ]
    )

    if (
        projet.statut
        == Projet.Statut.ANNULE
    ):

        return projet

    nouveau_statut = calculate_project_status(
        projet
    )

    if projet.statut != nouveau_statut:

        projet.statut = nouveau_statut

        projet.save(
            update_fields=[
                "statut",
            ]
        )

    return projet


# ============================================================
# SYNCHRONISATION GLOBALE
# ============================================================

def update_project_statuses():

    projets = (
        Projet.objects
        .prefetch_related(
            "reservations"
        )
        .all()
    )

    for projet in projets:

        if (
            projet.statut
            == Projet.Statut.ANNULE
        ):

            continue

        nouveau_statut = calculate_project_status(
            projet
        )

        if projet.statut != nouveau_statut:

            projet.statut = nouveau_statut

            projet.save(
                update_fields=[
                    "statut",
                ]
            )