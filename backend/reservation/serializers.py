from rest_framework import serializers

from inventory.models import Materiel
from projet.models import Projet

from emprunt.services import find_emprunt_conflicts

from .models import (
    Controle,
    ControleEquipement,
    Reservation,
)
from .services import find_conflicts


# ============================================================
# CONTRÔLE ÉQUIPEMENT
# ============================================================

class ControleEquipementSerializer(
    serializers.ModelSerializer
):

    materiel_nom = serializers.CharField(
        source="materiel.nom",
        read_only=True,
    )

    materiel_qr = serializers.CharField(
        source="materiel.qr_code",
        read_only=True,
    )

    etat_label = serializers.CharField(
        source="get_etat_display",
        read_only=True,
    )

    class Meta:

        model = ControleEquipement

        fields = "__all__"

        read_only_fields = [
            "id",
            "controle",
            "materiel_nom",
            "materiel_qr",
            "etat_label",
        ]


# ============================================================
# CONTRÔLE
# ============================================================

class ControleSerializer(
    serializers.ModelSerializer
):

    type_label = serializers.CharField(
        source="get_type_display",
        read_only=True,
    )

    statut_label = serializers.CharField(
        source="get_statut_display",
        read_only=True,
    )

    controleur_nom = serializers.SerializerMethodField()

    materiel_nom = serializers.CharField(
        source="reservation.materiel.nom",
        read_only=True,
    )

    materiel_qr = serializers.CharField(
        source="reservation.materiel.qr_code",
        read_only=True,
    )

    equipements = ControleEquipementSerializer(
        many=True,
        read_only=True,
    )

    class Meta:

        model = Controle

        fields = "__all__"

        read_only_fields = [
            "id",
            "reservation",
            "controleur",
            "date_controle",
            "statut",
            "type_label",
            "statut_label",
            "controleur_nom",
            "materiel_nom",
            "materiel_qr",
            "equipements",
        ]

    def get_controleur_nom(
        self,
        obj,
    ):

        if not obj.controleur:
            return ""

        return str(
            obj.controleur
        )


# ============================================================
# RÉSERVATION
# ============================================================

class ReservationSerializer(
    serializers.ModelSerializer
):

    # =========================================================
    # INFORMATIONS MATÉRIEL
    # =========================================================

    materiel_nom = serializers.CharField(
        source="materiel.nom",
        read_only=True,
    )

    materiel_qr = serializers.CharField(
        source="materiel.qr_code",
        read_only=True,
    )

    materiel_statut = serializers.CharField(
        source="materiel.statut",
        read_only=True,
    )

    # =========================================================
    # INFORMATIONS PROJET
    # =========================================================

    projet_nom = serializers.CharField(
        source="projet.nom",
        read_only=True,
    )

    projet_statut = serializers.CharField(
        source="projet.statut",
        read_only=True,
    )

    # =========================================================
    # INFORMATIONS UTILISATEUR
    # =========================================================

    utilisateur_nom = serializers.SerializerMethodField()

    # =========================================================
    # LABEL STATUT
    # =========================================================

    statut_label = serializers.CharField(
        source="get_statut_display",
        read_only=True,
    )

    # =========================================================
    # CONTRÔLES
    # =========================================================

    controles = ControleSerializer(
        many=True,
        read_only=True,
    )

    # =========================================================
    # META
    # =========================================================

    class Meta:

        model = Reservation

        fields = "__all__"

        read_only_fields = [
            "id",
            "utilisateur",
            "statut",
            "date_sortie_reelle",
            "date_retour_reelle",
            "materiel_nom",
            "materiel_qr",
            "materiel_statut",
            "projet_nom",
            "projet_statut",
            "utilisateur_nom",
            "statut_label",
            "controles",
        ]

    # =========================================================
    # UTILISATEUR
    # =========================================================

    def get_utilisateur_nom(
        self,
        obj,
    ):

        if not obj.utilisateur:
            return ""

        return str(
            obj.utilisateur
        )

    # =========================================================
    # VALIDATION
    # =========================================================

    def validate(
        self,
        data,
    ):

        instance = self.instance

        # -----------------------------------------------------
        # MATÉRIEL
        # -----------------------------------------------------

        materiel = data.get(
            "materiel",
            instance.materiel
            if instance
            else None,
        )

        if not materiel:

            raise serializers.ValidationError({
                "materiel":
                    "Le matériel est obligatoire."
            })

        # -----------------------------------------------------
        # MATÉRIEL ENFANT
        # -----------------------------------------------------

        if materiel.kit_parent_id:

            raise serializers.ValidationError({
                "materiel": (
                    "Un équipement associé ne peut pas "
                    "être réservé séparément. "
                    "Sélectionnez le matériel parent."
                )
            })

        # -----------------------------------------------------
        # PROJET
        # -----------------------------------------------------

        projet = data.get(
            "projet",
            instance.projet
            if instance
            else None,
        )

        if not projet:

            raise serializers.ValidationError({
                "projet":
                    "Le projet est obligatoire."
            })

        # -----------------------------------------------------
        # PROJET TERMINÉ
        # -----------------------------------------------------

        if (
            projet.statut
            == projet.Statut.TERMINE
        ):

            raise serializers.ValidationError({
                "projet": (
                    "Impossible de créer ou modifier "
                    "une réservation pour un projet terminé."
                )
            })

        # -----------------------------------------------------
        # DATES
        # -----------------------------------------------------

        debut = data.get(
            "date_sortie_prevue",
            instance.date_sortie_prevue
            if instance
            else None,
        )

        fin = data.get(
            "date_retour_prevue",
            instance.date_retour_prevue
            if instance
            else None,
        )

        if not debut or not fin:

            raise serializers.ValidationError(
                "Les dates de réservation sont obligatoires."
            )

        if fin <= debut:

            raise serializers.ValidationError({
                "date_retour_prevue": (
                    "La date de retour doit être "
                    "après la date de sortie."
                )
            })

        # -----------------------------------------------------
        # MATÉRIEL HORS SERVICE
        # -----------------------------------------------------

        if (
            materiel.statut
            == Materiel.Statut.HORS_SERVICE
        ):

            raise serializers.ValidationError({
                "materiel":
                    "Ce matériel est hors service."
            })

        # -----------------------------------------------------
        # MATÉRIEL EN MAINTENANCE
        # -----------------------------------------------------

        if (
            materiel.statut
            == Materiel.Statut.MAINTENANCE
        ):

            raise serializers.ValidationError({
                "materiel":
                    "Ce matériel est actuellement en maintenance."
            })

        # -----------------------------------------------------
        # MATÉRIEL EN TOURNAGE
        # -----------------------------------------------------

        if (
            materiel.statut
            == Materiel.Statut.TOURNAGE
            and not instance
        ):

            raise serializers.ValidationError({
                "materiel":
                    "Ce matériel est actuellement en tournage."
            })

        # -----------------------------------------------------
        # CONFLIT RÉSERVATION
        # -----------------------------------------------------

        conflit = (
            find_conflicts(
                materiel=materiel,
                date_sortie=debut,
                date_retour=fin,
                exclude_id=(
                    instance.pk
                    if instance
                    else None
                ),
            )
            .exclude(
                projet=projet
            )
            .select_related(
                "projet"
            )
            .first()
        )

        if conflit:

            raise serializers.ValidationError({
                "materiel": (
                    f"Conflit : {materiel.nom} "
                    f"est déjà réservé pour "
                    f"« {conflit.projet.nom} » "
                    f"sur cette période."
                )
            })

        # -----------------------------------------------------
        # CONFLIT EMPRUNT
        # -----------------------------------------------------

        conflit_emprunt = (
            find_emprunt_conflicts(
                materiel=materiel,
                date_depart=debut,
                date_retour=fin,
            )
            .select_related(
                "utilisateur"
            )
            .first()
        )

        if conflit_emprunt:

            raise serializers.ValidationError({
                "materiel": (
                    f"Conflit : {materiel.nom} "
                    "est déjà emprunté "
                    "sur cette période."
                )
            })

        return data