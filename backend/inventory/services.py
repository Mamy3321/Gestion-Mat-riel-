from django.db import transaction

from .models import Materiel


# ============================================================
# NORMALISATION QR CODE
# ============================================================

def normalize_qr_code(value):
    """
    Normalise un QR Code pour comparaison.

    Exemple :

        " CAM-001 "
        ->
        "cam-001"
    """

    if value is None:
        return ""

    return str(value).strip().casefold()


# ============================================================
# VÉRIFICATION QR CODE
# ============================================================

def verify_material_qr(
    materiel,
    qr_code,
):
    """
    Vérifie que le QR Code scanné correspond réellement
    au matériel concerné.

    Cette vérification est effectuée côté backend.
    """

    if not qr_code:
        raise ValueError(
            "Le QR Code du matériel est obligatoire."
        )

    expected_qr = normalize_qr_code(
        materiel.qr_code
    )

    scanned_qr = normalize_qr_code(
        qr_code
    )

    if not expected_qr:

        raise ValueError(
            "Ce matériel ne possède pas de QR Code configuré."
        )

    if expected_qr != scanned_qr:

        raise ValueError(
            "QR Code incorrect : le QR Code scanné "
            "ne correspond pas au matériel attendu."
        )

    return True


# ============================================================
# STATUT MATÉRIEL
# ============================================================

def set_material_status(
    materiel,
    status,
):
    """
    Modifie le statut du matériel uniquement
    si nécessaire.
    """

    if materiel.statut == status:
        return

    materiel.statut = status

    materiel.save(
        update_fields=[
            "statut",
        ]
    )


# ============================================================
# RESTAURER LE STATUT DU MATÉRIEL
# ============================================================

def restore_material_status(
    materiel,
):
    """
    Recalcule le statut physique réel du matériel.

    Règles :

    HORS_SERVICE
        -> reste HORS_SERVICE

    MAINTENANCE
        -> reste MAINTENANCE

    Emprunt EN_COURS / EN_RETARD
        -> EMPRUNTE

    Réservation SORTIE
        -> TOURNAGE

    RESERVEE
        -> ne provoque PAS TOURNAGE

    Aucun usage physique
        -> DISPO

    IMPORTANT :
    Le statut du projet n'est pas utilisé ici.
    """

    # Les imports sont locaux afin d'éviter
    # les imports circulaires entre apps.
    from emprunt.models import Emprunt
    from reservation.models import Reservation

    # --------------------------------------------------------
    # MATÉRIEL HORS SERVICE
    # --------------------------------------------------------

    if materiel.statut == Materiel.Statut.HORS_SERVICE:
        return

    # --------------------------------------------------------
    # MATÉRIEL EN MAINTENANCE
    # --------------------------------------------------------

    if materiel.statut == Materiel.Statut.MAINTENANCE:
        return

    # --------------------------------------------------------
    # EMPRUNT PHYSIQUEMENT ACTIF
    # --------------------------------------------------------

    emprunt_actif = (
        Emprunt.objects
        .filter(
            materiel=materiel,
            statut__in=(
                Emprunt.Statut.EN_COURS,
                Emprunt.Statut.EN_RETARD,
            ),
        )
        .exists()
    )

    if emprunt_actif:

        set_material_status(
            materiel,
            Materiel.Statut.EMPRUNTE,
        )

        return

    # --------------------------------------------------------
    # SORTIE PHYSIQUE POUR TOURNAGE
    # --------------------------------------------------------

    tournage_actif = (
        Reservation.objects
        .filter(
            materiel=materiel,
            statut=Reservation.Statut.SORTIE,
        )
        .exists()
    )

    if tournage_actif:

        set_material_status(
            materiel,
            Materiel.Statut.TOURNAGE,
        )

        return

    # --------------------------------------------------------
    # AUCUNE UTILISATION PHYSIQUE
    # --------------------------------------------------------

    set_material_status(
        materiel,
        Materiel.Statut.DISPO,
    )


# ============================================================
# MISE À JOUR STATUTS MATÉRIELS
# ============================================================

@transaction.atomic
def update_material_status():
    """
    Recalcule les statuts physiques de tous les matériels
    racines.

    Les matériels enfants d'un kit sont ignorés.
    """

    for materiel in (
        Materiel.objects
        .filter(
            kit_parent__isnull=True
        )
    ):

        restore_material_status(
            materiel
        )


# ============================================================
# SYNCHRONISATION COMPLÈTE DU MATÉRIEL
# ============================================================

def synchronize_materials():
    """
    Synchronise les statuts physiques de tous les
    matériels racines.
    """

    update_material_status()