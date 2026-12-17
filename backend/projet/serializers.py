from rest_framework import serializers

from .models import Projet
from reservation.serializers import ReservationSerializer


class ProjetSerializer(serializers.ModelSerializer):
    responsable_nom = serializers.CharField(source="responsable.__str__", read_only=True,
    )
    reservations = ReservationSerializer(many=True, read_only=True,
    )

    nb_materiels = serializers.IntegerField(source="reservations.count", read_only=True,
    )

    class Meta:
        model = Projet
        fields = "__all__"
        read_only_fields = ["responsable"]

    def validate(self, data):
        instance = self.instance

        debut = data.get(
            "date_debut",
            instance.date_debut if instance else None,
        )

        fin = data.get(
            "date_fin",
            instance.date_fin if instance else None,
        )

        if debut and fin and fin < debut:
            raise serializers.ValidationError({
                "date_fin":
                    "La date de fin doit être égale ou postérieure à la date de début."
            })

        return data