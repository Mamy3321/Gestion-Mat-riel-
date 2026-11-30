from uuid import uuid4

from rest_framework import status, viewsets
from rest_framework.decorators import action
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response

from accounts.models import User

from .models import Notification
from .serializers import NotificationSerializer


class NotificationViewSet(viewsets.ModelViewSet):

    serializer_class = NotificationSerializer

    permission_classes = [
        IsAuthenticated
    ]

    http_method_names = [
        "get",
        "post",
        "delete",
        "head",
        "options",
    ]

    # =========================================================
    # QUERYSET
    # =========================================================

    def get_queryset(self):

        return (
            Notification.objects
            .filter(
                utilisateur=self.request.user
            )
            .order_by(
                "-created"
            )
        )

    # =========================================================
    # LIRE UNE NOTIFICATION
    # =========================================================

    @action(
        detail=True,
        methods=["post"],
        url_path="lire",
    )
    def lire(
        self,
        request,
        pk=None,
    ):

        notification = self.get_object()

        notification.lu = True

        notification.save(
            update_fields=[
                "lu"
            ]
        )

        return Response(
            {
                "detail":
                    "Notification marquée comme lue."
            },
            status=status.HTTP_200_OK,
        )

    # =========================================================
    # TOUT LIRE
    # =========================================================

    @action(
        detail=False,
        methods=["post"],
        url_path="tout-lire",
    )
    def tout_lire(
        self,
        request,
    ):

        count = (
            Notification.objects
            .filter(
                utilisateur=request.user,
                lu=False,
            )
            .update(
                lu=True
            )
        )

        return Response(
            {
                "detail":
                    "Toutes les notifications "
                    "ont été marquées comme lues.",

                "count":
                    count,
            },
            status=status.HTTP_200_OK,
        )

    # =========================================================
    # ENVOYER
    # =========================================================

    @action(
        detail=False,
        methods=["post"],
        url_path="envoyer",
    )
    def envoyer(
        self,
        request,
    ):

        role = str(
            getattr(
                request.user,
                "role",
                "",
            )
        ).strip().lower()

        if role not in {
            "admin",
            "administrateur",
        }:

            return Response(
                {
                    "detail":
                        "Seuls les administrateurs "
                        "peuvent envoyer des notifications."
                },
                status=status.HTTP_403_FORBIDDEN,
            )

        destinataire = str(
            request.data.get(
                "destinataire",
                "",
            )
        ).strip().lower()

        cible = request.data.get(
            "cible"
        )

        titre = str(
            request.data.get(
                "titre",
                "",
            )
        ).strip()

        message = str(
            request.data.get(
                "message",
                "",
            )
        ).strip()

        if not titre:

            return Response(
                {
                    "titre":
                        "Le titre est obligatoire."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        if not message:

            return Response(
                {
                    "message":
                        "Le message est obligatoire."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        destinataires_valides = {
            "tout_le_monde",
            "administrateur",
            "equipe",
            "utilisateur",
        }

        if destinataire not in destinataires_valides:

            return Response(
                {
                    "destinataire": (
                        "Destinataire invalide. "
                        "Valeurs acceptées : "
                        "tout_le_monde, administrateur, "
                        "equipe, utilisateur."
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        utilisateurs = User.objects.filter(
            is_active=True
        )

        # =====================================================
        # TOUT LE MONDE
        # =====================================================

        if destinataire == "tout_le_monde":

            if cible not in (
                None,
                "",
                "tous",
                "tout_le_monde",
            ):

                return Response(
                    {
                        "cible": (
                            "Pour 'Tout le monde', "
                            "la cible doit être 'tous'."
                        )
                    },
                    status=status.HTTP_400_BAD_REQUEST,
                )

        # =====================================================
        # ADMINISTRATEURS
        # =====================================================

        elif destinataire == "administrateur":

            if cible in (
                None,
                "",
                "tous",
                "tous_les_administrateurs",
            ):

                utilisateurs = utilisateurs.filter(
                    role="admin"
                )

            else:

                try:
                    user_id = int(cible)

                except (
                    TypeError,
                    ValueError,
                ):

                    return Response(
                        {
                            "cible":
                                "Identifiant utilisateur invalide."
                        },
                        status=status.HTTP_400_BAD_REQUEST,
                    )

                utilisateurs = utilisateurs.filter(
                    id=user_id,
                    role="admin",
                )

        # =====================================================
        # EQUIPE
        # =====================================================

        elif destinataire == "equipe":

            if cible in (
                None,
                "",
                "tous",
                "toutes_les_equipes",
            ):

                utilisateurs = utilisateurs.filter(
                    role="equipe"
                )

            else:

                try:
                    user_id = int(cible)

                except (
                    TypeError,
                    ValueError,
                ):

                    return Response(
                        {
                            "cible":
                                "Identifiant utilisateur invalide."
                        },
                        status=status.HTTP_400_BAD_REQUEST,
                    )

                utilisateurs = utilisateurs.filter(
                    id=user_id,
                    role="equipe",
                )

        # =====================================================
        # UTILISATEUR SIMPLE
        # =====================================================

        elif destinataire == "utilisateur":

            if cible in (
                None,
                "",
                "tous",
                "tous_les_utilisateurs",
            ):

                utilisateurs = utilisateurs.filter(
                    role="utilisateur"
                )

            else:

                try:
                    user_id = int(cible)

                except (
                    TypeError,
                    ValueError,
                ):

                    return Response(
                        {
                            "cible":
                                "Identifiant utilisateur invalide."
                        },
                        status=status.HTTP_400_BAD_REQUEST,
                    )

                utilisateurs = utilisateurs.filter(
                    id=user_id,
                    role="utilisateur",
                )

        utilisateurs = list(
            utilisateurs
        )

        if not utilisateurs:

            return Response(
                {
                    "detail": (
                        "Aucun utilisateur correspondant "
                        "au destinataire sélectionné."
                    )
                },
                status=status.HTTP_404_NOT_FOUND,
            )

        notifications = []

        for utilisateur in utilisateurs:

            notifications.append(
                Notification(
                    utilisateur=utilisateur,
                    titre=titre,
                    message=message,
                    lu=False,
                    cle=(
                        f"admin-{request.user.id}-"
                        f"{uuid4().hex}"
                    ),
                )
            )

        Notification.objects.bulk_create(
            notifications
        )

        return Response(
            {
                "detail":
                    "Notification envoyée avec succès.",

                "destinataire":
                    destinataire,

                "cible":
                    cible or "tous",

                "nombre_destinataires":
                    len(notifications),
            },
            status=status.HTTP_201_CREATED,
        )