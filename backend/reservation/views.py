from django_filters.rest_framework import (
    DjangoFilterBackend,
)

from rest_framework import (
    serializers,
    status,
    viewsets,
)

from rest_framework.decorators import action
from rest_framework.response import Response

from accounts.permissions import RolePermission

from inventory.models import Materiel

from . import services
from .models import (
    Controle,
    Reservation,
)
from .serializers import ReservationSerializer


class ReservationViewSet(
    viewsets.ModelViewSet
):

    # =========================================================
    # QUERYSET
    # =========================================================

    queryset = (
        Reservation.objects
        .select_related(
            "materiel",
            "projet",
            "utilisateur",
        )
        .prefetch_related(
            "controles__controleur",
            "controles__equipements__materiel",
        )
        .order_by(
            "date_sortie_prevue",
            "id",
        )
    )

    serializer_class = ReservationSerializer

    permission_classes = [
        RolePermission,
    ]

    pagination_class = None

    filter_backends = [
        DjangoFilterBackend,
    ]

    filterset_fields = [
        "projet",
        "materiel",
        "statut",
        "utilisateur",
    ]

    # =========================================================
    # PERMISSIONS
    # =========================================================

    permission_map = {

        "list":
            "reservation.view_reservation",

        "retrieve":
            "reservation.view_reservation",

        "create":
            "reservation.add_reservation",

        "update":
            "reservation.change_reservation",

        "partial_update":
            "reservation.change_reservation",

        "destroy":
            "reservation.delete_reservation",

        "check_out":
            "reservation.sortie_materiel",

        "check_in":
            "reservation.entree_materiel",

        "controle":
            "reservation.view_reservation",

        "annuler":
            "reservation.gerer_reservation",

        "scan":
            "reservation.view_reservation",
    }

    # =========================================================
    # VALIDATION MATÉRIEL RACINE
    # =========================================================

    def _validate_root_material(
        self,
        materiel,
    ):

        if materiel.kit_parent_id:

            raise serializers.ValidationError({
                "materiel": (
                    "Un équipement associé ne peut pas "
                    "être réservé séparément. "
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

        materiel = (
            serializer.validated_data[
                "materiel"
            ]
        )

        self._validate_root_material(
            materiel
        )

        serializer.save(
            utilisateur=self.request.user
        )

    # =========================================================
    # UPDATE
    # =========================================================

    def perform_update(
        self,
        serializer,
    ):

        instance = serializer.instance

        if instance.statut in {
            Reservation.Statut.SORTIE,
            Reservation.Statut.RETOURNEE,
        }:

            raise serializers.ValidationError(
                "Une réservation déjà sortie ou retournée "
                "ne peut plus être modifiée."
            )

        materiel = serializer.validated_data.get(
            "materiel",
            instance.materiel,
        )

        self._validate_root_material(
            materiel
        )

        serializer.save()

    # =========================================================
    # DELETE
    # =========================================================

    def perform_destroy(
        self,
        instance,
    ):

        if instance.statut == (
            Reservation.Statut.SORTIE
        ):

            raise serializers.ValidationError(
                "Une réservation sortie "
                "doit d'abord être retournée."
            )

        if instance.statut == (
            Reservation.Statut.RETOURNEE
        ):

            raise serializers.ValidationError(
                "Une réservation retournée "
                "ne peut plus être supprimée."
            )

        instance.delete()

    # =========================================================
    # MANQUANTS
    # =========================================================

    def _get_manquants(
        self,
        reservation,
    ):

        controle = (
            reservation.controles
            .filter(
                type__in=[
                    Controle.Type.SORTIE,
                    Controle.Type.ENTREE,
                ]
            )
            .order_by(
                "-date_controle",
                "-id",
            )
            .first()
        )

        if not controle:

            return []

        return services.get_control_manquants(
            controle
        )

    # =========================================================
    # RÉPONSE SERVICE
    # =========================================================

    def _do(
        self,
        reservation,
        fn,
        *args,
        **kwargs,
    ):

        try:

            result = fn(
                reservation,
                *args,
                **kwargs,
            )

            reservation.refresh_from_db()

            data = self.get_serializer(
                reservation
            ).data

            manquants = self._get_manquants(
                reservation
            )

            return Response(
                {
                    "reservation": data,
                    "manquants": manquants,
                },
                status=status.HTTP_200_OK,
            )

        except ValueError as error:

            return Response(
                {
                    "detail": str(error),
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        except serializers.ValidationError as error:

            return Response(
                {
                    "detail": error.detail,
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

    # =========================================================
    # PERMISSION DYNAMIQUE
    # =========================================================

    def _has_action_permission(
        self,
        permission_code,
    ):

        user = self.request.user

        if getattr(
            user,
            "is_superuser",
            False,
        ):

            return True

        has_permission_method = getattr(
            user,
            "has_permission",
            None,
        )

        if callable(
            has_permission_method
        ):

            try:

                if has_permission_method(
                    permission_code
                ):

                    return True

            except Exception:
                pass

        try:

            if user.has_perm(
                permission_code
            ):

                return True

        except Exception:
            pass

        role = str(
            getattr(
                user,
                "role",
                "",
            )
        ).strip().lower()

        if role in {
            "admin",
            "administrateur",
        }:

            return True

        return False

    # =========================================================
    # CHECK OUT
    # =========================================================

    @action(
        detail=True,
        methods=["post"],
        url_path="check-out",
    )
    def check_out(
        self,
        request,
        pk=None,
    ):

        if not self._has_action_permission(
            "reservation.sortie_materiel"
        ):

            return Response(
                {
                    "detail": (
                        "Vous n'avez pas la permission "
                        "d'effectuer la sortie du matériel."
                    )
                },
                status=status.HTTP_403_FORBIDDEN,
            )

        reservation = self.get_object()

        qr_code = str(
            request.data.get(
                "qr_code",
                "",
            )
        ).strip()

        if not qr_code:

            return Response(
                {
                    "detail": (
                        "Le QR Code du matériel "
                        "est obligatoire."
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        controle_data = request.data.get(
            "controle",
            None,
        )

        return self._do(
            reservation,
            services.check_out,
            qr_code=qr_code,
            controle_data=controle_data,
            controleur=request.user,
        )

    # =========================================================
    # CHECK IN
    # =========================================================

    @action(
        detail=True,
        methods=["post"],
        url_path="check-in",
    )
    def check_in(
        self,
        request,
        pk=None,
    ):

        if not self._has_action_permission(
            "reservation.entree_materiel"
        ):

            return Response(
                {
                    "detail": (
                        "Vous n'avez pas la permission "
                        "d'effectuer le retour du matériel."
                    )
                },
                status=status.HTTP_403_FORBIDDEN,
            )

        reservation = self.get_object()

        qr_code = str(
            request.data.get(
                "qr_code",
                "",
            )
        ).strip()

        if not qr_code:

            return Response(
                {
                    "detail": (
                        "Le QR Code du matériel "
                        "est obligatoire."
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        notes = str(
            request.data.get(
                "notes",
                "",
            )
        ).strip()

        controle_data = request.data.get(
            "controle",
            None,
        )

        return self._do(
            reservation,
            services.check_in,
            notes=notes,
            qr_code=qr_code,
            controle_data=controle_data,
            controleur=request.user,
        )

    # =========================================================
    # CONTRÔLE
    # =========================================================

    @action(
        detail=True,
        methods=["post"],
        url_path="controle",
    )
    def controle(
        self,
        request,
        pk=None,
    ):

        reservation = self.get_object()

        type_controle = str(
            request.data.get(
                "type",
                "",
            )
        ).strip().lower()

        if type_controle not in {
            Controle.Type.SORTIE,
            Controle.Type.ENTREE,
        }:

            return Response(
                {
                    "detail": (
                        "Type de contrôle invalide. "
                        "Utilisez 'sortie' ou 'entree'."
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        permission_code = (
            "reservation.sortie_materiel"
            if type_controle
            == Controle.Type.SORTIE
            else "reservation.entree_materiel"
        )

        if not self._has_action_permission(
            permission_code
        ):

            return Response(
                {
                    "detail": (
                        "Vous n'avez pas la permission "
                        "d'effectuer ce contrôle."
                    )
                },
                status=status.HTTP_403_FORBIDDEN,
            )

        controle_data = dict(
            request.data
        )

        controle_data.pop(
            "type",
            None,
        )

        try:

            controle_obj = (
                services.update_control(
                    reservation=reservation,
                    type_controle=type_controle,
                    controleur=request.user,
                    controle_data=controle_data,
                )
            )

            reservation.refresh_from_db()

            return Response(
                {
                    "reservation":
                        self.get_serializer(
                            reservation
                        ).data,

                    "controle":
                        self._serialize_control(
                            controle_obj
                        ),

                    "manquants":
                        services.get_control_manquants(
                            controle_obj
                        ),
                },
                status=status.HTTP_200_OK,
            )

        except ValueError as error:

            return Response(
                {
                    "detail": str(error),
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

    # =========================================================
    # SERIALIZE CONTRÔLE
    # =========================================================

    def _serialize_control(
        self,
        controle,
    ):

        equipements = []

        for equipement in (
            controle.equipements
            .select_related("materiel")
            .all()
        ):

            equipements.append({
                "id": equipement.id,
                "materiel_id":
                    equipement.materiel_id,
                "materiel_nom":
                    equipement.materiel.nom,
                "materiel_qr":
                    equipement.materiel.qr_code,
                "presente":
                    equipement.presente,
                "etat":
                    equipement.etat,
                "observation":
                    equipement.observation,
            })

        return {
            "id": controle.id,
            "reservation_id":
                controle.reservation_id,
            "type":
                controle.type,
            "type_label":
                controle.get_type_display(),
            "statut":
                controle.statut,
            "statut_label":
                controle.get_statut_display(),
            "controleur_id":
                controle.controleur_id,
            "controleur_nom":
                str(controle.controleur),
            "date_controle":
                controle.date_controle,
            "materiel_present":
                controle.materiel_present,
            "etat_materiel":
                controle.etat_materiel,
            "observation":
                controle.observation,
            "equipements":
                equipements,
        }

    # =========================================================
    # SCAN GLOBAL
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

        action_name = str(
            request.data.get(
                "action",
                "",
            )
        ).strip().lower()

        if action_name not in {
            "out",
            "in",
        }:

            return Response(
                {
                    "detail": (
                        "Action invalide. "
                        "Utilisez 'out' pour une sortie "
                        "ou 'in' pour un retour."
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        permission_code = (
            "reservation.sortie_materiel"
            if action_name == "out"
            else "reservation.entree_materiel"
        )

        if not self._has_action_permission(
            permission_code
        ):

            return Response(
                {
                    "detail": (
                        "Vous n'avez pas la permission "
                        "d'effectuer cette opération."
                    )
                },
                status=status.HTTP_403_FORBIDDEN,
            )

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
                        "Le QR Code du matériel est obligatoire."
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
                    "detail": (
                        "QR Code incorrect : "
                        "aucun matériel correspondant."
                    ),
                    "qr_code": qr_code,
                },
                status=status.HTTP_404_NOT_FOUND,
            )

        # =====================================================
        # SORTIE
        # =====================================================

        if action_name == "out":

            reservation = (
                Reservation.objects
                .select_related(
                    "materiel",
                    "projet",
                    "utilisateur",
                )
                .filter(
                    materiel=materiel,
                    statut=Reservation.Statut.RESERVEE,
                )
                .order_by(
                    "date_sortie_prevue",
                    "id",
                )
                .first()
            )

            if reservation is None:

                return Response(
                    {
                        "detail": (
                            "Aucune réservation active "
                            "n'est trouvée pour ce matériel."
                        ),
                        "qr_code":
                            materiel.qr_code,
                        "materiel":
                            materiel.nom,
                    },
                    status=status.HTTP_404_NOT_FOUND,
                )

            return self._do(
                reservation,
                services.check_out,
                qr_code=qr_code,
                controle_data=request.data.get(
                    "controle",
                    None,
                ),
                controleur=request.user,
            )

        # =====================================================
        # RETOUR
        # =====================================================

        reservation = (
            Reservation.objects
            .select_related(
                "materiel",
                "projet",
                "utilisateur",
            )
            .filter(
                materiel=materiel,
                statut=Reservation.Statut.SORTIE,
            )
            .order_by(
                "-date_sortie_reelle",
                "-id",
            )
            .first()
        )

        if reservation is None:

            return Response(
                {
                    "detail": (
                        "Ce matériel n'est actuellement "
                        "pas sorti."
                    ),
                    "qr_code":
                        materiel.qr_code,
                    "materiel":
                        materiel.nom,
                },
                status=status.HTTP_404_NOT_FOUND,
            )

        notes = str(
            request.data.get(
                "notes",
                "",
            )
        ).strip()

        return self._do(
            reservation,
            services.check_in,
            notes=notes,
            qr_code=qr_code,
            controle_data=request.data.get(
                "controle",
                None,
            ),
            controleur=request.user,
        )

    # =========================================================
    # ANNULER
    # =========================================================

    @action(
        detail=True,
        methods=["post"],
        url_path="annuler",
    )
    def annuler(
        self,
        request,
        pk=None,
    ):

        if not self._has_action_permission(
            "reservation.gerer_reservation"
        ):

            return Response(
                {
                    "detail": (
                        "Vous n'avez pas la permission "
                        "de retirer cette réservation."
                    )
                },
                status=status.HTTP_403_FORBIDDEN,
            )

        reservation = self.get_object()

        try:

            services.cancel_reservation(
                reservation
            )

            reservation.refresh_from_db()

            return Response(
                self.get_serializer(
                    reservation
                ).data,
                status=status.HTTP_200_OK,
            )

        except ValueError as error:

            return Response(
                {
                    "detail": str(error),
                },
                status=status.HTTP_400_BAD_REQUEST,
            )