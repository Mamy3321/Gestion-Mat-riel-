from rest_framework import serializers

from .models import (
    Categorie,
    Maintenance,
    Materiel,
)


# ============================================================
# CATEGORIE
# ============================================================

class CategorieSerializer(
    serializers.ModelSerializer
):

    class Meta:
        model = Categorie
        fields = "__all__"


# ============================================================
# MATERIEL — LECTURE
# ============================================================

class MaterielSerializer(
    serializers.ModelSerializer
):

    categorie_nom = serializers.CharField(
        source="categorie.nom",
        read_only=True,
    )

    kit_parent_nom = serializers.CharField(
        source="kit_parent.nom",
        read_only=True,
        default=None,
    )

    accessoires = serializers.SerializerMethodField()

    class Meta:
        model = Materiel
        fields = "__all__"

        read_only_fields = [
            "id",
            "qr_code",
            "statut",
            "categorie_nom",
            "kit_parent_nom",
            "accessoires",
        ]

    # ========================================================
    # EQUIPEMENTS DU PARENT
    # ========================================================

    def get_accessoires(self, obj):

        return [
            {
                "id": accessoire.id,

                "nom": accessoire.nom,

                "qr_code": accessoire.qr_code,

                "categorie": (
                    accessoire.categorie.nom
                    if accessoire.categorie
                    else ""
                ),

                "marque": (
                    accessoire.marque
                    or ""
                ),

                "modele": (
                    accessoire.modele
                    or ""
                ),

                "numero_serie": (
                    accessoire.numero_serie
                    or ""
                ),

                "etat": (
                    accessoire.etat
                    or ""
                ),
            }

            for accessoire
            in obj.accessoires.all()
        ]


# ============================================================
# CREATION / MODIFICATION MATERIEL
# ============================================================

class MaterielCreateSerializer(
    serializers.ModelSerializer
):

    class Meta:
        model = Materiel
        fields = "__all__"

        read_only_fields = [
            "id",
            "qr_code",
        ]

    # ========================================================
    # VALIDATION
    # ========================================================

    def validate(self, attrs):

        parent = attrs.get(
            "kit_parent"
        )

        # ----------------------------------------------------
        # Aucun parent
        # ----------------------------------------------------

        if parent is None:
            return attrs

        # ----------------------------------------------------
        # Un matériel ne peut pas être son propre parent
        # ----------------------------------------------------

        if (
            self.instance is not None
            and parent.pk == self.instance.pk
        ):

            raise serializers.ValidationError(
                {
                    "kit_parent": (
                        "Un matériel ne peut pas "
                        "être son propre kit parent."
                    )
                }
            )

        return attrs

    # ========================================================
    # CREATION
    # ========================================================

    def create(
        self,
        validated_data,
    ):
        """
        Tout nouveau matériel est créé avec
        le statut Disponible.

        Même si le frontend envoie un autre statut
        lors de la création, le statut initial reste
        Disponible.
        """

        validated_data["statut"] = (
            Materiel.Statut.DISPO
        )

        return super().create(
            validated_data
        )

    # ========================================================
    # MODIFICATION
    # ========================================================

    def update(
        self,
        instance,
        validated_data,
    ):
        """
        Lors de la modification d'un matériel,
        le statut envoyé par le formulaire est accepté.

        Les valeurs autorisées sont celles définies
        dans Materiel.Statut :

            dispo
            tournage
            emprunte
            maintenance
            hors_service
        """

        if "statut" in validated_data:

            statut = validated_data["statut"]

            # ------------------------------------------------
            # Vérification explicite du statut
            # ------------------------------------------------

            valid_statuses = {
                choice[0]
                for choice
                in Materiel.Statut.choices
            }

            if statut not in valid_statuses:

                raise serializers.ValidationError(
                    {
                        "statut": (
                            "Statut matériel invalide."
                        )
                    }
                )

        return super().update(
            instance,
            validated_data,
        )


# ============================================================
# MAINTENANCE
# ============================================================

class MaintenanceSerializer(
    serializers.ModelSerializer
):

    materiel_nom = serializers.CharField(
        source="materiel.nom",
        read_only=True,
    )

    class Meta:
        model = Maintenance
        fields = "__all__"