from django_filters.rest_framework import DjangoFilterBackend

from rest_framework import (
    filters,
    serializers,
    status,
    viewsets,
)

from rest_framework.decorators import action
from rest_framework.response import Response

from accounts.permissions import RolePermission

from inventory.models import Materiel

from . import services
from .models import Emprunt
from .serializers import EmpruntSerializer


class EmpruntViewSet(viewsets.ModelViewSet):

    queryset = (
        Emprunt.objects
        .select_related(
            "materiel",
            "utilisateur",
            "created_by",
        )
        .order_by("-created")
    )

    serializer_class = EmpruntSerializer

    permission_classes = [
        RolePermission,
    ]

    permission_map = {

        "list":
            "emprunt.view_emprunt",

        "retrieve":
            "emprunt.view_emprunt",

        "create":
            "emprunt.add_emprunt",

        "update":
            "emprunt.change_emprunt",

        "partial_update":
            "emprunt.change_emprunt",

        "destroy":
            "emprunt.delete_emprunt",

        "start":
            "emprunt.change_emprunt",

        "retourner":
            "emprunt.change_emprunt",

        "return_item":
            "emprunt.change_emprunt",

        "annuler":
            "emprunt.change_emprunt",

        "scan":
            "emprunt.change_emprunt",
    }

    pagination_class = None

    filter_backends = [
        DjangoFilterBackend,
        filters.SearchFilter,
    ]

    filterset_fields = [
        "materiel",
        "utilisateur",
        "statut",
    ]

    search_fields = [
        "materiel__nom",
        "materiel__qr_code",
        "nom_emprunteur",
        "motif",
        "notes",
    ]

    # =========================================================
    # QUERYSET
    # =========================================================

    def get_queryset(self):

        services.synchronize_emprunts()

        return (
            Emprunt.objects
            .select_related(
                "materiel",
                "utilisateur",
                "created_by",
            )
            .order_by("-created")
        )

    # =========================================================
    # VALIDATION MATÉRIEL
    # =========================================================

    def _validate_root_material(
        self,
        materiel,
    ):

        if materiel.kit_parent_id:

            raise serializers.ValidationError({
                "materiel": (
                    "Un équipement associé ne peut pas "
                    "être emprunté séparément. "
                    "Sélectionnez le matériel parent."
                )
            })

        return materiel

    # =========================================================
    # CREATE
    # =========================================================

    def perform_create(
        self,
        serializer,
    ):

        user = self.request.user

        if (
            not user
            or not user.is_authenticated
        ):
            raise serializers.ValidationError({
                "detail":
                    "Un utilisateur connecté "
                    "est nécessaire."
            })

        materiel = serializer.validated_data[
            "materiel"
        ]

        self._validate_root_material(
            materiel
        )

        serializer.save(
            utilisateur=user,
            created_by=user,
        )

    # =========================================================
    # UPDATE
    # =========================================================

    def perform_update(
        self,
        serializer,
    ):

        instance = serializer.instance

        if instance.statut in (
            Emprunt.Statut.RETOURNE,
            Emprunt.Statut.ANNULE,
        ):
            raise serializers.ValidationError(
                "Un emprunt terminé ou annulé "
                "ne peut plus être modifié."
            )

        materiel = serializer.validated_data.get(
            "materiel",
            instance.materiel,
        )

        self._validate_root_material(
            materiel
        )

        serializer.save(
            utilisateur=instance.utilisateur,
            created_by=instance.created_by,
        )

    # =========================================================
    # DELETE
    # =========================================================

    def destroy(
        self,
        request,
        *args,
        **kwargs,
    ):

        emprunt = self.get_object()

        if emprunt.statut in (
            Emprunt.Statut.RETOURNE,
            Emprunt.Statut.ANNULE,
        ):
            return Response(
                {
                    "detail":
                        "Un emprunt terminé ou annulé "
                        "ne peut pas être supprimé."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        materiel = emprunt.materiel

        response = super().destroy(
            request,
            *args,
            **kwargs,
        )

        if materiel:
            services.restore_material_status(
                materiel
            )

        return response

    # =========================================================
    # EXECUTION SERVICE
    # =========================================================

    def _do(
        self,
        emprunt,
        fn,
        *args,
        **kwargs,
    ):

        try:

            fn(
                emprunt,
                *args,
                **kwargs,
            )

            emprunt.refresh_from_db()

            return Response(
                self.get_serializer(
                    emprunt
                ).data,
                status=status.HTTP_200_OK,
            )

        except ValueError as error:

            return Response(
                {
                    "detail": str(error)
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

    # =========================================================
    # SORTIE
    # =========================================================

    @action(
        detail=True,
        methods=["post"],
        url_path="start",
    )
    def start(
        self,
        request,
        pk=None,
    ):

        emprunt = self.get_object()

        qr_code = str(
            request.data.get(
                "qr_code",
                "",
            )
        ).strip()

        if not qr_code:
            return Response(
                {
                    "detail":
                        "Le QR Code du matériel "
                        "est obligatoire."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        if emprunt.statut != Emprunt.Statut.PLANIFIE:
            return Response(
                {
                    "detail":
                        "Seul un emprunt planifié "
                        "peut être sorti."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        return self._do(
            emprunt,
            services.start_emprunt,
            qr_code,
        )

    # =========================================================
    # RETOUR
    # =========================================================

    @action(
        detail=True,
        methods=["post"],
        url_path="retourner",
    )
    def retourner(
        self,
        request,
        pk=None,
    ):

        emprunt = self.get_object()

        qr_code = str(
            request.data.get(
                "qr_code",
                "",
            )
        ).strip()

        etat = str(
            request.data.get(
                "etat",
                "",
            )
        ).strip().lower()

        if not qr_code:
            return Response(
                {
                    "detail":
                        "Le QR Code du matériel "
                        "est obligatoire."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        if not etat:
            return Response(
                {
                    "detail":
                        "L'état du matériel "
                        "est obligatoire."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        allowed_states = {
            Materiel.Etat.BON,
            Materiel.Etat.USE,
            Materiel.Etat.HS,
        }

        if etat not in allowed_states:
            return Response(
                {
                    "detail":
                        "État du matériel invalide. "
                        "Valeurs autorisées : bon, use, hs."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        if emprunt.statut not in (
            Emprunt.Statut.EN_COURS,
            Emprunt.Statut.EN_RETARD,
        ):
            return Response(
                {
                    "detail":
                        "Seul un emprunt en cours "
                        "ou en retard peut être retourné."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        return self._do(
            emprunt,
            services.return_emprunt,
            qr_code,
            request.data.get(
                "notes",
                "",
            ),
            etat,
        )

    # =========================================================
    # ANCIEN ENDPOINT /return
    # =========================================================

    @action(
        detail=True,
        methods=["post"],
        url_path="return",
    )
    def return_item(
        self,
        request,
        pk=None,
    ):

        emprunt = self.get_object()

        qr_code = str(
            request.data.get(
                "qr_code",
                "",
            )
        ).strip()

        etat = str(
            request.data.get(
                "etat",
                "",
            )
        ).strip().lower()

        if not qr_code:
            return Response(
                {
                    "detail":
                        "Le QR Code du matériel "
                        "est obligatoire."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        if not etat:
            return Response(
                {
                    "detail":
                        "L'état du matériel "
                        "est obligatoire."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        allowed_states = {
            Materiel.Etat.BON,
            Materiel.Etat.USE,
            Materiel.Etat.HS,
        }

        if etat not in allowed_states:
            return Response(
                {
                    "detail":
                        "État du matériel invalide. "
                        "Valeurs autorisées : bon, use, hs."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        if emprunt.statut not in (
            Emprunt.Statut.EN_COURS,
            Emprunt.Statut.EN_RETARD,
        ):
            return Response(
                {
                    "detail":
                        "Seul un emprunt en cours "
                        "ou en retard peut être retourné."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        return self._do(
            emprunt,
            services.return_emprunt,
            qr_code,
            request.data.get(
                "notes",
                "",
            ),
            etat,
        )

    # =========================================================
    # ANNULER
    # =========================================================

    @action(
        detail=True,
        methods=["post"],
    )
    def annuler(
        self,
        request,
        pk=None,
    ):

        emprunt = self.get_object()

        if emprunt.statut != Emprunt.Statut.PLANIFIE:
            return Response(
                {
                    "detail":
                        "Seul un emprunt planifié "
                        "peut être annulé."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        return self._do(
            emprunt,
            services.cancel_emprunt,
        )

    # =========================================================
    # SCAN QR GLOBAL
    # =========================================================

    @action(
        detail=False,
        methods=["post"],
        url_path="scan",
    )
    def scan(
        self,
        request,
    ):

        qr_code = str(
            request.data.get(
                "qr_code",
                "",
            )
        ).strip()

        if not qr_code:
            return Response(
                {
                    "detail":
                        "Le QR Code est obligatoire."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        materiel = (
            Materiel.objects
            .filter(
                qr_code__iexact=qr_code,
                kit_parent__isnull=True,
            )
            .first()
        )

        if not materiel:
            return Response(
                {
                    "detail":
                        "QR Code incorrect."
                },
                status=status.HTTP_404_NOT_FOUND,
            )

        action_name = str(
            request.data.get(
                "action",
                "out",
            )
        ).strip().lower()

        # =====================================================
        # SORTIE
        # =====================================================

        if action_name == "out":

            emprunt = (
                Emprunt.objects
                .filter(
                    materiel=materiel,
                    statut=Emprunt.Statut.PLANIFIE,
                )
                .order_by(
                    "date_depart_prevue"
                )
                .first()
            )

            if not emprunt:
                return Response(
                    {
                        "detail":
                            f"Aucun emprunt planifié "
                            f"à sortir pour {materiel.nom}."
                    },
                    status=status.HTTP_404_NOT_FOUND,
                )

            return self._do(
                emprunt,
                services.start_emprunt,
                qr_code,
            )

        # =====================================================
        # RETOUR
        # =====================================================

        if action_name == "in":

            emprunt = (
                Emprunt.objects
                .filter(
                    materiel=materiel,
                    statut__in=(
                        Emprunt.Statut.EN_COURS,
                        Emprunt.Statut.EN_RETARD,
                    ),
                )
                .order_by(
                    "date_depart_prevue"
                )
                .first()
            )

            if not emprunt:
                return Response(
                    {
                        "detail":
                            f"Aucun emprunt en cours "
                            f"pour {materiel.nom}."
                    },
                    status=status.HTTP_404_NOT_FOUND,
                )

            etat = str(
                request.data.get(
                    "etat",
                    "",
                )
            ).strip().lower()

            if not etat:
                return Response(
                    {
                        "detail":
                            "L'état du matériel "
                            "est obligatoire pour le retour."
                    },
                    status=status.HTTP_400_BAD_REQUEST,
                )

            allowed_states = {
                Materiel.Etat.BON,
                Materiel.Etat.USE,
                Materiel.Etat.HS,
            }

            if etat not in allowed_states:
                return Response(
                    {
                        "detail":
                            "État du matériel invalide. "
                            "Valeurs autorisées : bon, use, hs."
                    },
                    status=status.HTTP_400_BAD_REQUEST,
                )

            return self._do(
                emprunt,
                services.return_emprunt,
                qr_code,
                request.data.get(
                    "notes",
                    "",
                ),
                etat,
            )

        return Response(
            {
                "detail": (
                    "Action invalide. "
                    "Utilisez 'out' ou 'in'."
                )
            },
            status=status.HTTP_400_BAD_REQUEST,
        )