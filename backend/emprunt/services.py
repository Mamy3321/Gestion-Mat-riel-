from django.db import transaction
from django.utils import timezone

from inventory.models import Materiel
from inventory.services import (
    restore_material_status,
    set_material_status,
)

from .models import Emprunt


# ============================================================
# STATUTS ACTIFS
# ============================================================

EMPRUNTS_ACTIFS = (
    Emprunt.Statut.PLANIFIE,
    Emprunt.Statut.EN_COURS,
    Emprunt.Statut.EN_RETARD,
)


# ============================================================
# ÉTATS AUTORISÉS AU RETOUR
# ============================================================

ETATS_RETOUR_AUTORISES = (
    Materiel.Etat.BON,
    Materiel.Etat.USE,
    Materiel.Etat.HS,
)


# ============================================================
# OUTILS DATE
# ============================================================

def _local_date(value):
    """
    Convertit une date ou datetime en date locale.
    """

    if value is None:
        return None

    if hasattr(value, "date"):

        if timezone.is_aware(value):
            return timezone.localtime(value).date()

        return value.date()

    return value


def _today():
    """
    Retourne la date locale actuelle.
    """
    return timezone.localdate()


# ============================================================
# CONFLITS EMPRUNT
# ============================================================

def find_emprunt_conflicts(
    materiel,
    date_depart,
    date_retour,
    exclude_id=None,
):
    """
    Retourne les emprunts actifs qui se chevauchent.
    """

    if date_depart is None or date_retour is None:
        return Emprunt.objects.none()

    qs = Emprunt.objects.filter(
        materiel=materiel,
        statut__in=EMPRUNTS_ACTIFS,
        date_depart_prevue__lt=date_retour,
        date_retour_prevue__gt=date_depart,
    )

    if exclude_id is not None:
        qs = qs.exclude(pk=exclude_id)

    return qs


# ============================================================
# VALIDATION QR
# ============================================================

def _validate_qr(emprunt, qr_code):
    """
    Vérifie que le QR scanné correspond exactement
    au matériel de l'emprunt.
    """

    qr_code = str(qr_code or "").strip()

    if not qr_code:
        raise ValueError(
            "Le QR Code du matériel est obligatoire."
        )

    materiel = emprunt.materiel

    if not materiel:
        raise ValueError(
            "Cet emprunt ne possède aucun matériel."
        )

    expected_qr = str(
        materiel.qr_code or ""
    ).strip()

    if not expected_qr:
        raise ValueError(
            "Ce matériel ne possède pas de QR Code."
        )

    if qr_code.lower() != expected_qr.lower():
        raise ValueError(
            "QR Code incorrect. "
            "Le QR Code scanné ne correspond pas "
            "au matériel de cet emprunt."
        )


# ============================================================
# VALIDATION ÉTAT RETOUR
# ============================================================

def _validate_return_etat(etat):
    """
    Vérifie que l'état choisi lors du retour
    est autorisé.

    Neuf n'est volontairement pas autorisé ici.
    """

    etat = str(etat or "").strip().lower()

    if not etat:
        raise ValueError(
            "L'état du matériel est obligatoire lors du retour."
        )

    if etat not in ETATS_RETOUR_AUTORISES:
        raise ValueError(
            "État du matériel invalide. "
            "Les états autorisés sont : Bon, Usé ou Hors service."
        )

    return etat


# ============================================================
# DÉMARRER EMPRUNT
# ============================================================

@transaction.atomic
def start_emprunt(
    emprunt,
    qr_code=None,
):
    """
    Sortie physique d'un emprunt.

    PLANIFIE
        +
    QR exact
        ↓
    EN_COURS

    Matériel :
    DISPO → EMPRUNTE
    """

    emprunt = (
        Emprunt.objects
        .select_for_update()
        .select_related("materiel")
        .get(pk=emprunt.pk)
    )

    if emprunt.statut != Emprunt.Statut.PLANIFIE:

        if emprunt.statut == Emprunt.Statut.EN_COURS:
            raise ValueError(
                "Cet emprunt est déjà en cours."
            )

        if emprunt.statut == Emprunt.Statut.EN_RETARD:
            raise ValueError(
                "Cet emprunt est déjà en retard."
            )

        if emprunt.statut == Emprunt.Statut.RETOURNE:
            raise ValueError(
                "Cet emprunt est déjà retourné."
            )

        if emprunt.statut == Emprunt.Statut.ANNULE:
            raise ValueError(
                "Cet emprunt est annulé."
            )

        raise ValueError(
            "Cet emprunt ne peut pas être sorti."
        )

    _validate_qr(
        emprunt,
        qr_code,
    )

    materiel = emprunt.materiel

    if materiel.kit_parent_id:
        raise ValueError(
            "Un équipement associé ne peut pas "
            "être emprunté séparément."
        )

    if materiel.statut == Materiel.Statut.HORS_SERVICE:
        raise ValueError(
            "Ce matériel est hors service."
        )

    if materiel.statut == Materiel.Statut.MAINTENANCE:
        raise ValueError(
            "Ce matériel est actuellement en maintenance."
        )

    if materiel.statut == Materiel.Statut.EMPRUNTE:
        raise ValueError(
            "Ce matériel est déjà emprunté."
        )

    if materiel.statut == Materiel.Statut.TOURNAGE:
        raise ValueError(
            "Ce matériel est actuellement utilisé "
            "pour un tournage."
        )

    from reservation.models import Reservation

    reservation_sortie = (
        Reservation.objects
        .filter(
            materiel=materiel,
            statut=Reservation.Statut.SORTIE,
        )
        .exists()
    )

    if reservation_sortie:
        raise ValueError(
            "Ce matériel est actuellement utilisé "
            "pour un tournage."
        )

    from reservation.services import find_conflicts

    conflits_reservations = find_conflicts(
        materiel=materiel,
        date_sortie=emprunt.date_depart_prevue,
        date_retour=emprunt.date_retour_prevue,
    )

    if conflits_reservations.exists():
        raise ValueError(
            "Ce matériel possède une réservation "
            "qui entre en conflit avec cet emprunt."
        )

    conflits_emprunts = find_emprunt_conflicts(
        materiel=materiel,
        date_depart=emprunt.date_depart_prevue,
        date_retour=emprunt.date_retour_prevue,
        exclude_id=emprunt.id,
    )

    if conflits_emprunts.exists():
        raise ValueError(
            "Ce matériel possède déjà un emprunt "
            "qui entre en conflit avec celui-ci."
        )

    emprunt.statut = Emprunt.Statut.EN_COURS

    if not emprunt.date_depart_reelle:
        emprunt.date_depart_reelle = timezone.now()

    emprunt.save(
        update_fields=[
            "statut",
            "date_depart_reelle",
        ]
    )

    set_material_status(
        materiel,
        Materiel.Statut.EMPRUNTE,
    )

    return emprunt


# ============================================================
# RETOUR EMPRUNT
# ============================================================

@transaction.atomic
def return_emprunt(
    emprunt,
    qr_code=None,
    notes="",
    etat=None,
):
    """
    Retour physique d'un emprunt.

    EN_COURS / EN_RETARD
        +
    QR exact
        +
    état du matériel
        ↓
    RETOURNE

    Matériel :
    EMPRUNTE → DISPO

    Et l'état choisi est enregistré directement
    dans Materiel.etat.
    """

    emprunt = (
        Emprunt.objects
        .select_for_update()
        .select_related("materiel")
        .get(pk=emprunt.pk)
    )

    if emprunt.statut not in (
        Emprunt.Statut.EN_COURS,
        Emprunt.Statut.EN_RETARD,
    ):
        raise ValueError(
            "Seul un emprunt en cours ou en retard "
            "peut être retourné."
        )

    _validate_qr(
        emprunt,
        qr_code,
    )

    materiel = emprunt.materiel

    if materiel is None:
        raise ValueError(
            "Cet emprunt ne possède aucun matériel."
        )

    etat = _validate_return_etat(etat)

    emprunt.statut = Emprunt.Statut.RETOURNE
    emprunt.date_retour_reelle = timezone.now()

    notes = str(notes or "").strip()

    if notes:
        emprunt.notes = notes

        emprunt.save(
            update_fields=[
                "statut",
                "date_retour_reelle",
                "notes",
            ]
        )

    else:
        emprunt.save(
            update_fields=[
                "statut",
                "date_retour_reelle",
            ]
        )

    restore_material_status(
        materiel
    )

    materiel.etat = etat

    materiel.save(
        update_fields=[
            "etat",
        ]
    )

    return emprunt


# ============================================================
# ANNULATION
# ============================================================

@transaction.atomic
def cancel_emprunt(
    emprunt,
):
    """
    Annule uniquement un emprunt planifié.
    """

    emprunt = (
        Emprunt.objects
        .select_for_update()
        .select_related("materiel")
        .get(pk=emprunt.pk)
    )

    if emprunt.statut != Emprunt.Statut.PLANIFIE:
        raise ValueError(
            "Seul un emprunt planifié peut être annulé."
        )

    emprunt.statut = Emprunt.Statut.ANNULE

    emprunt.save(
        update_fields=[
            "statut",
        ]
    )

    if emprunt.materiel:
        restore_material_status(
            emprunt.materiel
        )

    return emprunt


# ============================================================
# SYNCHRONISATION DES EMPRUNTS
# ============================================================

def update_emprunts():
    """
    Synchronise automatiquement les emprunts.

    RÈGLES :

    1. PLANIFIE
       → ne devient JAMAIS EN_COURS automatiquement.

    2. PLANIFIE
       → doit obligatoirement être démarré
         avec le bouton "Sortie" + QR Code.

    3. EN_COURS
       → devient EN_RETARD lorsque
         date_retour_prevue est dépassée.

    4. EN_RETARD
       → reste EN_RETARD jusqu'au retour
         physique avec QR Code.

    5. Le matériel reste EMPRUNTE tant que
       l'emprunt est EN_COURS ou EN_RETARD.
    """

    now = timezone.now()

    emprunts_en_cours = (
        Emprunt.objects
        .filter(
            statut=Emprunt.Statut.EN_COURS,
            date_retour_prevue__lt=now,
        )
        .select_related("materiel")
    )

    for emprunt in emprunts_en_cours:

        emprunt.statut = Emprunt.Statut.EN_RETARD

        emprunt.save(
            update_fields=[
                "statut",
            ]
        )

        if emprunt.materiel:
            set_material_status(
                emprunt.materiel,
                Materiel.Statut.EMPRUNTE,
            )

        from notification.services import (
            create_late_notification,
        )

        create_late_notification(
            emprunt
        )

    emprunts_en_cours_non_retard = (
        Emprunt.objects
        .filter(
            statut=Emprunt.Statut.EN_COURS,
            date_retour_prevue__gte=now,
        )
        .select_related("materiel")
    )

    for emprunt in emprunts_en_cours_non_retard:

        if emprunt.materiel:
            set_material_status(
                emprunt.materiel,
                Materiel.Statut.EMPRUNTE,
            )

    emprunts_retard = (
        Emprunt.objects
        .filter(
            statut=Emprunt.Statut.EN_RETARD
        )
        .select_related("materiel")
    )

    for emprunt in emprunts_retard:

        if emprunt.materiel:
            set_material_status(
                emprunt.materiel,
                Materiel.Statut.EMPRUNTE,
            )


# ============================================================
# ALIAS PUBLIC
# ============================================================

def synchronize_emprunts():
    """
    Alias public pour la synchronisation des emprunts.
    """
    return update_emprunts()