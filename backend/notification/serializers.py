from rest_framework import serializers

from accounts.models import User

from .models import Notification


class NotificationSerializer(serializers.ModelSerializer):
    utilisateur_nom = serializers.SerializerMethodField()

    class Meta:
        model = Notification

        fields = [
            "id",
            "utilisateur",
            "utilisateur_nom",
            "titre",
            "message",
            "lu",
            "created",
        ]

        read_only_fields = [
            "id",
            "utilisateur_nom",
            "lu",
            "created",
        ]

    def get_utilisateur_nom(self, obj):
        if not obj.utilisateur:
            return ""

        return (
            obj.utilisateur.get_full_name()
            or obj.utilisateur.username
            or obj.utilisateur.email
        )


class NotificationCreateSerializer(serializers.ModelSerializer):
    utilisateur_ids = serializers.ListField(
        child=serializers.IntegerField(),
        required=False,
        write_only=True,
    )

    class Meta:
        model = Notification

        fields = [
            "id",
            "utilisateur",
            "utilisateur_ids",
            "titre",
            "message",
            "lu",
            "created",
        ]

        read_only_fields = [
            "id",
            "lu",
            "created",
        ]

        extra_kwargs = {
            "utilisateur": {
                "required": False,
                "allow_null": True,
            },
        }

    def validate_titre(self, value):
        value = value.strip()

        if not value:
            raise serializers.ValidationError(
                "Le titre est obligatoire."
            )

        return value

    def validate_message(self, value):
        value = value.strip()

        if not value:
            raise serializers.ValidationError(
                "Le message est obligatoire."
            )

        return value

    def validate(self, attrs):
        utilisateur = attrs.get("utilisateur")
        utilisateur_ids = attrs.get("utilisateur_ids")

        if not utilisateur and not utilisateur_ids:
            raise serializers.ValidationError({
                "destinataire":
                    "Sélectionnez au moins un destinataire."
            })

        if utilisateur and utilisateur_ids:
            raise serializers.ValidationError({
                "destinataire":
                    "Utilisez soit utilisateur, soit utilisateur_ids."
            })

        if utilisateur_ids:
            attrs["utilisateur_ids"] = list(
                dict.fromkeys(utilisateur_ids)
            )

        return attrs


class NotificationRecipientSerializer(serializers.ModelSerializer):
    nom_complet = serializers.SerializerMethodField()

    class Meta:
        model = User

        fields = [
            "id",
            "username",
            "first_name",
            "last_name",
            "email",
            "nom_complet",
        ]

    def get_nom_complet(self, obj):
        return (
            obj.get_full_name()
            or obj.username
        )