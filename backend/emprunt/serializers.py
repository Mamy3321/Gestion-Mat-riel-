from rest_framework import serializers

from inventory.models import Materiel

from .models import Emprunt
from reservation.services import find_conflicts
from emprunt.services import find_emprunt_conflicts


class EmpruntSerializer(serializers.ModelSerializer):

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

    utilisateur_nom = serializers.CharField(
        source="utilisateur.__str__",
        read_only=True,
    )

    created_by_nom = serializers.CharField(
        source="created_by.__str__",
        read_only=True,
    )

    statut_label = serializers.CharField(
        source="get_statut_display",
        read_only=True,
    )

    class Meta:
        model = Emprunt
        fields = "__all__"

        read_only_fields = [
            "utilisateur",
            "statut",
            "date_depart_reelle",
            "date_retour_reelle",
            "created_by",
            "created",
        ]

    def validate(self, data):

        instance = self.instance

        # =====================================================
        # NOM EMPRUNTEUR
        # =====================================================

        nom_emprunteur = data.get(
            "nom_emprunteur",
            instance.nom_emprunteur
            if instance
            else None,
        )

        if not nom_emprunteur:
            raise serializers.ValidationError({
                "nom_emprunteur":
                    "Le nom de la personne qui emprunte "
                    "le matériel est obligatoire."
            })

        nom_emprunteur = str(
            nom_emprunteur
        ).strip()

        if not nom_emprunteur:
            raise serializers.ValidationError({
                "nom_emprunteur":
                    "Le nom de la personne qui emprunte "
                    "le matériel est obligatoire."
            })

        data["nom_emprunteur"] = nom_emprunteur

        # =====================================================
        # MATÉRIEL
        # =====================================================

        materiel = data.get(
            "materiel",
            instance.materiel
            if instance
            else None,
        )

        debut = data.get(
            "date_depart_prevue",
            instance.date_depart_prevue
            if instance
            else None,
        )

        fin = data.get(
            "date_retour_prevue",
            instance.date_retour_prevue
            if instance
            else None,
        )

        if not materiel:
            raise serializers.ValidationError({
                "materiel":
                    "Le matériel est obligatoire."
            })

        if not debut or not fin:
            raise serializers.ValidationError(
                "Les dates de l'emprunt sont obligatoires."
            )

        if fin < debut:
            raise serializers.ValidationError({
                "date_retour_prevue":
                    "La date de retour ne peut pas "
                    "être avant la date de départ."
            })

        # =====================================================
        # CHILD EQUIPMENT
        # =====================================================

        if materiel.kit_parent_id:
            raise serializers.ValidationError({
                "materiel": (
                    "Un équipement associé ne peut pas "
                    "être emprunté séparément. "
                    "Sélectionnez le matériel parent."
                )
            })

        # =====================================================
        # MATÉRIEL
        # =====================================================

        if materiel.statut == Materiel.Statut.HORS_SERVICE:
            raise serializers.ValidationError(
                "Ce matériel est hors service."
            )

        if materiel.statut == Materiel.Statut.MAINTENANCE:
            raise serializers.ValidationError(
                "Ce matériel est actuellement "
                "en maintenance."
            )

        # Pendant une modification, l'emprunt existant
        # peut conserver son matériel.
        if (
            instance is None
            or materiel.pk != instance.materiel_id
        ):

            if materiel.statut == Materiel.Statut.TOURNAGE:
                raise serializers.ValidationError(
                    "Ce matériel est actuellement "
                    "utilisé pour un tournage."
                )

            if materiel.statut == Materiel.Statut.EMPRUNTE:
                raise serializers.ValidationError(
                    "Ce matériel est actuellement "
                    "emprunté."
                )

        # =====================================================
        # CONFLITS RÉSERVATION
        # =====================================================

        conflit = (
            find_conflicts(
                materiel,
                debut,
                fin,
            )
            .exclude(projet__isnull=True)
            .select_related("projet")
            .first()
        )

        if conflit:
            raise serializers.ValidationError(
                f"Conflit : {materiel.nom} est déjà réservé "
                f"pour « {conflit.projet.nom} » "
                f"sur cette période."
            )

        # =====================================================
        # CONFLITS EMPRUNTS
        # =====================================================

        conflit_emprunt = (
            find_emprunt_conflicts(
                materiel,
                debut,
                fin,
                instance.pk
                if instance
                else None,
            )
            .select_related("utilisateur")
            .first()
        )

        if conflit_emprunt:
            raise serializers.ValidationError(
                f"Conflit : {materiel.nom} est déjà emprunté "
                f"sur cette période."
            )

        return data