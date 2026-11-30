from django.db import transaction
from django.utils import timezone

from inventory.models import Materiel
from inventory.services import (
    restore_material_status,
    set_material_status,
    verify_material_qr,
)

from .models import (
    Controle,
    ControleEquipement,
    Reservation,
)


# ============================================================
# STATUTS ACTIFS
# ============================================================

ACTIVES = (
    Reservation.Statut.RESERVEE,
    Reservation.Statut.SORTIE,
)


# ============================================================
# PROJET
# ============================================================

def _validate_project_for_movement(
    reservation,
):
    """
    Vérifie que le projet autorise encore
    les mouvements de matériel.
    """

    projet = reservation.projet

    if not projet:

        raise ValueError(
            "Cette réservation n'est associée "
            "à aucun projet."
        )

    if (
        projet.statut
        == projet.Statut.TERMINE
    ):

        raise ValueError(
            "Le projet est terminé. "
            "Aucune sortie, entrée ou modification "
            "de matériel n'est autorisée."
        )

    return projet


def _sync_project_status(
    projet,
):
    """
    Recalcule uniquement le statut
    du projet concerné.
    """

    from projet.services import (
        update_project_status,
    )

    update_project_status(
        projet
    )


# ============================================================
# CONFLITS
# ============================================================

def find_conflicts(
    materiel,
    date_sortie,
    date_retour,
    exclude_id=None,
):
    """
    Retourne les réservations actives
    qui se chevauchent.
    """

    if (
        date_sortie is None
        or date_retour is None
    ):

        return Reservation.objects.none()

    queryset = Reservation.objects.filter(
        materiel=materiel,
        statut__in=ACTIVES,
        date_sortie_prevue__lt=date_retour,
        date_retour_prevue__gt=date_sortie,
    )

    if exclude_id is not None:

        queryset = queryset.exclude(
            pk=exclude_id
        )

    return queryset


# ============================================================
# CONTRÔLE
# ============================================================

def _ensure_control_equipements(
    controle,
):
    """
    Synchronise les équipements du matériel parent
    avec le contrôle.

    Aucun équipement enfant n'est réservé séparément.
    """

    materiel = controle.reservation.materiel

    accessoires = (
        materiel.accessoires
        .all()
        .order_by("nom", "id")
    )

    existing_ids = set(
        controle.equipements.values_list(
            "materiel_id",
            flat=True,
        )
    )

    a_creer = []

    for accessoire in accessoires:

        if accessoire.id in existing_ids:
            continue

        a_creer.append(
            ControleEquipement(
                controle=controle,
                materiel=accessoire,
            )
        )

    if a_creer:

        ControleEquipement.objects.bulk_create(
            a_creer
        )

    return (
        controle.equipements
        .select_related("materiel")
        .all()
        .order_by("materiel__nom", "id")
    )


def _calculate_control_status(
    controle,
):
    """
    Détermine automatiquement le statut du contrôle.

    EN_COURS
        → checklist encore incomplète

    INCOMPLET
        → matériel ou équipement manquant

    ANOMALIE
        → matériel ou équipement HS

    VALIDE
        → tout est présent et sans anomalie
    """

    if controle.materiel_present is None:

        return Controle.Statut.EN_COURS

    if not controle.materiel_present:

        return Controle.Statut.INCOMPLET

    if (
        controle.etat_materiel
        == Materiel.Etat.HS
    ):

        return Controle.Statut.ANOMALIE

    equipements = list(
        controle.equipements
        .select_related("materiel")
        .all()
    )

    for equipement in equipements:

        if equipement.presente is None:

            return Controle.Statut.EN_COURS

    for equipement in equipements:

        if not equipement.presente:

            return Controle.Statut.INCOMPLET

    for equipement in equipements:

        if (
            equipement.etat
            == Materiel.Etat.HS
        ):

            return Controle.Statut.ANOMALIE

    return Controle.Statut.VALIDE


def _get_or_create_control(
    reservation,
    type_controle,
    controleur,
):
    """
    Récupère ou crée le contrôle unique
    SORTIE ou ENTREE de la réservation.
    """

    controle, created = (
        Controle.objects
        .select_for_update()
        .get_or_create(
            reservation=reservation,
            type=type_controle,
            defaults={
                "controleur": controleur,
            },
        )
    )

    if controleur and controle.controleur_id != controleur.id:

        controle.controleur = controleur

        controle.save(
            update_fields=[
                "controleur",
                "date_controle",
            ]
        )

    _ensure_control_equipements(
        controle
    )

    return controle


def _apply_control_data(
    controle,
    controle_data,
):
    """
    Applique les données envoyées par le frontend.

    Format attendu :

    {
        "materiel_present": true,
        "etat_materiel": "bon",
        "observation": "",
        "equipements": [
            {
                "materiel_id": 12,
                "presente": true,
                "etat": "bon",
                "observation": ""
            }
        ]
    }
    """

    if controle_data is None:

        controle.statut = (
            _calculate_control_status(
                controle
            )
        )

        controle.save(
            update_fields=[
                "statut",
                "date_controle",
            ]
        )

        return controle

    if not isinstance(
        controle_data,
        dict,
    ):

        raise ValueError(
            "Le champ 'controle' doit être un objet."
        )

    # --------------------------------------------------------
    # PARENT
    # --------------------------------------------------------

    if "materiel_present" in controle_data:

        value = controle_data[
            "materiel_present"
        ]

        if value is not None and not isinstance(
            value,
            bool,
        ):

            raise ValueError(
                "materiel_present doit être true, false ou null."
            )

        controle.materiel_present = value

    if "etat_materiel" in controle_data:

        value = controle_data[
            "etat_materiel"
        ]

        valid_values = {
            choice[0]
            for choice in Materiel.Etat.choices
        }

        if value not in valid_values and value is not None:

            raise ValueError(
                "État du matériel invalide."
            )

        controle.etat_materiel = value

    if "observation" in controle_data:

        controle.observation = str(
            controle_data.get(
                "observation",
                "",
            )
        ).strip()

    controle.save(
        update_fields=[
            "materiel_present",
            "etat_materiel",
            "observation",
            "date_controle",
        ]
    )

    # --------------------------------------------------------
    # ÉQUIPEMENTS
    # --------------------------------------------------------

    equipements_data = controle_data.get(
        "equipements",
        None,
    )

    if equipements_data is not None:

        if not isinstance(
            equipements_data,
            list,
        ):

            raise ValueError(
                "equipements doit être une liste."
            )

        controle_equipements = {
            item.materiel_id: item
            for item in (
                controle.equipements
                .select_related("materiel")
                .all()
            )
        }

        parent = controle.reservation.materiel

        child_ids = set(
            parent.accessoires.values_list(
                "id",
                flat=True,
            )
        )

        received_ids = set()

        for item in equipements_data:

            if not isinstance(
                item,
                dict,
            ):

                raise ValueError(
                    "Chaque équipement du contrôle "
                    "doit être un objet."
                )

            materiel_id = item.get(
                "materiel_id"
            )

            if not materiel_id:

                raise ValueError(
                    "materiel_id est obligatoire "
                    "pour chaque équipement."
                )

            if materiel_id in received_ids:

                raise ValueError(
                    "Un même équipement ne peut "
                    "pas être contrôlé deux fois."
                )

            received_ids.add(
                materiel_id
            )

            if materiel_id not in child_ids:

                raise ValueError(
                    "Un équipement envoyé dans le contrôle "
                    "n'appartient pas au matériel parent."
                )

            controle_equipement = (
                controle_equipements.get(
                    materiel_id
                )
            )

            if controle_equipement is None:

                raise ValueError(
                    "Équipement de contrôle introuvable."
                )

            presente = item.get(
                "presente",
                None,
            )

            if (
                presente is not None
                and not isinstance(
                    presente,
                    bool,
                )
            ):

                raise ValueError(
                    "presente doit être true, false ou null."
                )

            etat = item.get(
                "etat",
                None,
            )

            valid_values = {
                choice[0]
                for choice in Materiel.Etat.choices
            }

            if (
                etat not in valid_values
                and etat is not None
            ):

                raise ValueError(
                    "État d'un équipement invalide."
                )

            controle_equipement.presente = (
                presente
            )

            controle_equipement.etat = (
                etat
            )

            controle_equipement.observation = str(
                item.get(
                    "observation",
                    "",
                )
            ).strip()

            controle_equipement.save(
                update_fields=[
                    "presente",
                    "etat",
                    "observation",
                ]
            )

    # --------------------------------------------------------
    # STATUT AUTOMATIQUE
    # --------------------------------------------------------

    controle.statut = (
        _calculate_control_status(
            controle
        )
    )

    controle.save(
        update_fields=[
            "statut",
            "date_controle",
        ]
    )

    return controle


def update_control(
    reservation,
    type_controle,
    controleur,
    controle_data,
):
    """
    Crée ou met à jour le contrôle d'une réservation.
    """

    if type_controle not in {
        Controle.Type.SORTIE,
        Controle.Type.ENTREE,
    }:

        raise ValueError(
            "Type de contrôle invalide."
        )

    if (
        type_controle
        == Controle.Type.SORTIE
        and reservation.statut
        != Reservation.Statut.SORTIE
    ):

        raise ValueError(
            "Le contrôle de sortie nécessite "
            "une réservation déjà sortie."
        )

    if (
        type_controle
        == Controle.Type.ENTREE
        and reservation.statut
        != Reservation.Statut.RETOURNEE
    ):

        raise ValueError(
            "Le contrôle d'entrée nécessite "
            "une réservation déjà retournée."
        )

    controle = _get_or_create_control(
        reservation=reservation,
        type_controle=type_controle,
        controleur=controleur,
    )

    return _apply_control_data(
        controle,
        controle_data,
    )


def get_control_manquants(
    controle,
):
    """
    Retourne les éléments manquants.
    """

    manquants = []

    if controle.materiel_present is False:

        manquants.append(
            controle.reservation.materiel.nom
        )

    for equipement in (
        controle.equipements
        .select_related("materiel")
        .filter(presente=False)
    ):

        manquants.append(
            equipement.materiel.nom
        )

    return manquants


# ============================================================
# SORTIE
# ============================================================

@transaction.atomic
def check_out(
    reservation,
    qr_code=None,
    controle_data=None,
    controleur=None,
):
    """
    Effectue la sortie physique du matériel parent.

    Le contrôle est ensuite créé automatiquement
    pour le parent et tous ses accessoires.

    RESERVEE
        ↓
    QR vérifié
        ↓
    SORTIE
        ↓
    matériel = TOURNAGE
        ↓
    contrôle SORTIE
    """

    reservation = (
        Reservation.objects
        .select_for_update()
        .select_related(
            "materiel",
            "projet",
            "utilisateur",
        )
        .get(
            pk=reservation.pk
        )
    )

    projet = _validate_project_for_movement(
        reservation
    )

    if (
        reservation.statut
        != Reservation.Statut.RESERVEE
    ):

        raise ValueError(
            "Cette réservation ne peut pas "
            "être sortie. Elle doit être "
            "au statut « Réservée »."
        )

    materiel = reservation.materiel

    if not materiel:

        raise ValueError(
            "Cette réservation ne possède "
            "aucun matériel."
        )

    if materiel.kit_parent_id:

        raise ValueError(
            "Un équipement associé ne peut pas "
            "être sorti séparément. "
            "Utilisez le matériel parent."
        )

    verify_material_qr(
        materiel,
        qr_code,
    )

    if (
        materiel.statut
        == Materiel.Statut.HORS_SERVICE
    ):

        raise ValueError(
            "Ce matériel est hors service."
        )

    if (
        materiel.statut
        == Materiel.Statut.MAINTENANCE
    ):

        raise ValueError(
            "Ce matériel est actuellement "
            "en maintenance."
        )

    if (
        materiel.statut
        == Materiel.Statut.EMPRUNTE
    ):

        raise ValueError(
            "Ce matériel est actuellement emprunté."
        )

    if (
        materiel.statut
        == Materiel.Statut.TOURNAGE
    ):

        raise ValueError(
            "Ce matériel est déjà en tournage."
        )

    if (
        materiel.statut
        != Materiel.Statut.DISPO
    ):

        raise ValueError(
            "Ce matériel n'est pas disponible "
            "pour la sortie."
        )

    from emprunt.models import Emprunt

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

        raise ValueError(
            "Ce matériel est actuellement emprunté."
        )

    conflits_reservations = find_conflicts(
        materiel=materiel,
        date_sortie=reservation.date_sortie_prevue,
        date_retour=reservation.date_retour_prevue,
        exclude_id=reservation.id,
    )

    if conflits_reservations.exists():

        raise ValueError(
            "Ce matériel possède une autre "
            "réservation qui entre en conflit "
            "avec cette sortie."
        )

    from emprunt.services import (
        find_emprunt_conflicts,
    )

    conflits_emprunts = find_emprunt_conflicts(
        materiel=materiel,
        date_depart=reservation.date_sortie_prevue,
        date_retour=reservation.date_retour_prevue,
    )

    if conflits_emprunts.exists():

        raise ValueError(
            "Ce matériel est déjà concerné "
            "par un emprunt sur cette période."
        )

    # --------------------------------------------------------
    # SORTIE
    # --------------------------------------------------------

    reservation.statut = (
        Reservation.Statut.SORTIE
    )

    reservation.date_sortie_reelle = (
        timezone.now()
    )

    reservation.save(
        update_fields=[
            "statut",
            "date_sortie_reelle",
        ]
    )

    # --------------------------------------------------------
    # MATÉRIEL → TOURNAGE
    # --------------------------------------------------------

    set_material_status(
        materiel,
        Materiel.Statut.TOURNAGE,
    )

    # --------------------------------------------------------
    # CONTRÔLE SORTIE
    # --------------------------------------------------------

    controle = _get_or_create_control(
        reservation=reservation,
        type_controle=Controle.Type.SORTIE,
        controleur=controleur,
    )

    _apply_control_data(
        controle,
        controle_data,
    )

    # --------------------------------------------------------
    # PROJET
    # --------------------------------------------------------

    _sync_project_status(
        projet
    )

    return reservation


# ============================================================
# RETOUR
# ============================================================

@transaction.atomic
def check_in(
    reservation,
    notes="",
    qr_code=None,
    controle_data=None,
    controleur=None,
):
    """
    Effectue le retour physique.

    SORTIE
        ↓
    QR vérifié
        ↓
    RETOURNEE
        ↓
    matériel = DISPONIBLE
        ↓
    contrôle ENTREE
    """

    reservation = (
        Reservation.objects
        .select_for_update()
        .select_related(
            "materiel",
            "projet",
            "utilisateur",
        )
        .get(
            pk=reservation.pk
        )
    )

    projet = _validate_project_for_movement(
        reservation
    )

    if (
        reservation.statut
        != Reservation.Statut.SORTIE
    ):

        raise ValueError(
            "Cette réservation n'est pas "
            "actuellement sortie."
        )

    materiel = reservation.materiel

    if not materiel:

        raise ValueError(
            "Cette réservation ne possède "
            "aucun matériel."
        )

    verify_material_qr(
        materiel,
        qr_code,
    )

    # --------------------------------------------------------
    # RETOUR
    # --------------------------------------------------------

    reservation.statut = (
        Reservation.Statut.RETOURNEE
    )

    reservation.date_retour_reelle = (
        timezone.now()
    )

    update_fields = [
        "statut",
        "date_retour_reelle",
    ]

    if notes:

        reservation.notes = notes

        update_fields.append(
            "notes"
        )

    reservation.save(
        update_fields=update_fields
    )

    # --------------------------------------------------------
    # MATÉRIEL → DISPONIBLE
    # --------------------------------------------------------

    restore_material_status(
        materiel
    )

    # --------------------------------------------------------
    # CONTRÔLE ENTRÉE
    # --------------------------------------------------------

    controle = _get_or_create_control(
        reservation=reservation,
        type_controle=Controle.Type.ENTREE,
        controleur=controleur,
    )

    _apply_control_data(
        controle,
        controle_data,
    )

    # --------------------------------------------------------
    # PROJET
    # --------------------------------------------------------

    _sync_project_status(
        projet
    )

    return reservation


# ============================================================
# ANNULATION
# ============================================================

@transaction.atomic
def cancel_reservation(
    reservation,
):
    """
    Annule une réservation avant sortie.
    """

    reservation = (
        Reservation.objects
        .select_for_update()
        .select_related(
            "materiel",
            "projet",
        )
        .get(
            pk=reservation.pk
        )
    )

    projet = _validate_project_for_movement(
        reservation
    )

    if (
        reservation.statut
        == Reservation.Statut.RETOURNEE
    ):

        raise ValueError(
            "Une réservation retournée "
            "ne peut plus être annulée."
        )

    if (
        reservation.statut
        == Reservation.Statut.SORTIE
    ):

        raise ValueError(
            "Une réservation déjà sortie "
            "doit d'abord être retournée."
        )

    if (
        reservation.statut
        == Reservation.Statut.ANNULEE
    ):

        raise ValueError(
            "Cette réservation est déjà annulée."
        )

    if (
        reservation.statut
        != Reservation.Statut.RESERVEE
    ):

        raise ValueError(
            "Seule une réservation active "
            "peut être retirée."
        )

    reservation.statut = (
        Reservation.Statut.ANNULEE
    )

    reservation.save(
        update_fields=[
            "statut",
        ]
    )

    restore_material_status(
        reservation.materiel
    )

    _sync_project_status(
        projet
    )

    return reservation