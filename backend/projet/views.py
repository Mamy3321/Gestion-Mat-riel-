from io import BytesIO

from django.db import transaction
from django.http import HttpResponse
from django.utils import timezone
from django_filters.rest_framework import DjangoFilterBackend

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import getSampleStyleSheet
from reportlab.platypus import (
    Paragraph,
    SimpleDocTemplate,
    Spacer,
    Table,
    TableStyle,
)

from rest_framework import filters, serializers, status, viewsets
from rest_framework.decorators import action
from rest_framework.response import Response

from accounts.permissions import RolePermission

from inventory.models import Materiel

from emprunt.models import Emprunt
from reservation.models import Reservation

from . import services
from .models import Projet
from .serializers import ProjetSerializer


class ProjetViewSet(viewsets.ModelViewSet):
    queryset = (
        Projet.objects
        .select_related("responsable")
        .prefetch_related(
            "equipe",
            "reservations__materiel",
            "reservations__projet",
            "reservations__utilisateur",
            "reservations__controles__controleur",
            "reservations__controles__equipements__materiel",
        )
    )

    serializer_class = ProjetSerializer

    permission_classes = [
        RolePermission,
    ]

    pagination_class = None

    permission_map = {
        "list": "projet.view_projet",
        "retrieve": "projet.view_projet",
        "create": "projet.add_projet",
        "update": "projet.change_projet",
        "partial_update": "projet.change_projet",
        "destroy": "projet.delete_projet",
        "materiels_disponibles": "projet.view_projet",
        "ajouter_materiel": "projet.change_projet",
        "kit_list": "projet.view_projet",
    }

    filter_backends = [
        DjangoFilterBackend,
        filters.SearchFilter,
    ]

    filterset_fields = [
        "statut",
        "responsable",
    ]

    search_fields = [
        "nom",
        "lieu",
    ]

    # =========================================================
    # SYNCHRONISATION
    # =========================================================

    def _sync_project_statuses(self):

        services.update_project_statuses()

    # =========================================================
    # LIST
    # =========================================================

    def list(
        self,
        request,
        *args,
        **kwargs,
    ):

        self._sync_project_statuses()

        return super().list(
            request,
            *args,
            **kwargs,
        )

    # =========================================================
    # DETAIL
    # =========================================================

    def retrieve(
        self,
        request,
        *args,
        **kwargs,
    ):

        self._sync_project_statuses()

        return super().retrieve(
            request,
            *args,
            **kwargs,
        )

    # =========================================================
    # CREATE
    # =========================================================

    def perform_create(
        self,
        serializer,
    ):

        serializer.save(
            responsable=self.request.user
        )

        self._sync_project_statuses()

    # =========================================================
    # UPDATE
    # =========================================================

    def perform_update(
        self,
        serializer,
    ):

        ancien = self.get_object()

        nouveau_debut = serializer.validated_data.get(
            "date_debut",
            ancien.date_debut,
        )

        nouveau_fin = serializer.validated_data.get(
            "date_fin",
            ancien.date_fin,
        )

        if nouveau_fin < nouveau_debut:

            raise serializers.ValidationError({
                "date_fin": (
                    "La date de fin doit être égale "
                    "ou postérieure à la date de début."
                )
            })

        dates_changees = (
            nouveau_debut != ancien.date_debut
            or nouveau_fin != ancien.date_fin
        )

        if dates_changees:

            reservations = (
                ancien.reservations
                .filter(
                    statut__in=(
                        Reservation.Statut.RESERVEE,
                        Reservation.Statut.SORTIE,
                    )
                )
                .select_related(
                    "materiel"
                )
            )

            conflits = []

            for reservation in reservations:

                materiel = reservation.materiel

                conflit = (
                    Reservation.objects
                    .filter(
                        materiel=materiel,
                        statut__in=(
                            Reservation.Statut.RESERVEE,
                            Reservation.Statut.SORTIE,
                        ),
                        date_sortie_prevue__lt=nouveau_fin,
                        date_retour_prevue__gt=nouveau_debut,
                    )
                    .exclude(
                        pk=reservation.pk
                    )
                    .exclude(
                        projet=ancien
                    )
                    .select_related(
                        "projet"
                    )
                    .first()
                )

                if conflit:

                    conflits.append(
                        f"{materiel.nom} : "
                        f"déjà réservé pour "
                        f"« {conflit.projet.nom} »"
                    )

                conflit_emprunt = (
                    Emprunt.objects
                    .filter(
                        materiel=materiel,
                        statut__in=(
                            Emprunt.Statut.PLANIFIE,
                            Emprunt.Statut.EN_COURS,
                            Emprunt.Statut.EN_RETARD,
                        ),
                        date_depart_prevue__lt=nouveau_fin,
                        date_retour_prevue__gt=nouveau_debut,
                    )
                    .select_related(
                        "utilisateur"
                    )
                    .first()
                )

                if conflit_emprunt:

                    conflits.append(
                        f"{materiel.nom} : "
                        "déjà emprunté sur cette période"
                    )

            if conflits:

                raise serializers.ValidationError({
                    "date_debut":
                        "Impossible de modifier les dates.",

                    "conflits":
                        conflits,
                })

        with transaction.atomic():

            projet = serializer.save()

            if dates_changees:

                projet.reservations.filter(
                    statut__in=(
                        Reservation.Statut.RESERVEE,
                        Reservation.Statut.SORTIE,
                    )
                ).update(
                    date_sortie_prevue=projet.date_debut,
                    date_retour_prevue=projet.date_fin,
                )

        self._sync_project_statuses()

    # =========================================================
    # MATÉRIELS DISPONIBLES
    # =========================================================

    @action(
        detail=True,
        methods=["get"],
        url_path="materiels-disponibles",
    )
    def materiels_disponibles(
        self,
        request,
        pk=None,
    ):

        self._sync_project_statuses()

        projet = self.get_object()

        materiels = (
            Materiel.objects
            .filter(
                kit_parent__isnull=True
            )
            .select_related(
                "categorie"
            )
            .order_by(
                "nom"
            )
        )

        deja_ids = set(
            projet.reservations
            .filter(
                statut__in=(
                    Reservation.Statut.RESERVEE,
                    Reservation.Statut.SORTIE,
                )
            )
            .values_list(
                "materiel_id",
                flat=True,
            )
        )

        result = []

        for materiel in materiels:

            base = {
                "id": materiel.id,
                "nom": materiel.nom,
                "categorie_nom": (
                    materiel.categorie.nom
                    if materiel.categorie
                    else ""
                ),
                "qr_code": materiel.qr_code,
                "statut": materiel.statut,
                "disponible": False,
                "deja_dans_projet": False,
                "raison": None,
                "conflit_projet": None,
                "conflit_emprunt": None,
                "conflit_debut": None,
                "conflit_fin": None,
            }

            if materiel.id in deja_ids:

                base.update({
                    "disponible": True,
                    "deja_dans_projet": True,
                    "raison": "Déjà dans ce projet",
                })

                result.append(base)

                continue

            if (
                materiel.statut
                == Materiel.Statut.HORS_SERVICE
            ):

                base["raison"] = "Hors service"

                result.append(base)

                continue

            if (
                materiel.statut
                == Materiel.Statut.MAINTENANCE
            ):

                base["raison"] = "En maintenance"

                result.append(base)

                continue

            conflit = (
                Reservation.objects
                .filter(
                    materiel=materiel,
                    statut__in=(
                        Reservation.Statut.RESERVEE,
                        Reservation.Statut.SORTIE,
                    ),
                    date_sortie_prevue__lt=projet.date_fin,
                    date_retour_prevue__gt=projet.date_debut,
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

                base.update({
                    "raison":
                        "Déjà réservé sur cette période",

                    "conflit_projet":
                        conflit.projet.nom,

                    "conflit_debut":
                        conflit.date_sortie_prevue,

                    "conflit_fin":
                        conflit.date_retour_prevue,
                })

                result.append(base)

                continue

            conflit_emprunt = (
                Emprunt.objects
                .filter(
                    materiel=materiel,
                    statut__in=(
                        Emprunt.Statut.PLANIFIE,
                        Emprunt.Statut.EN_COURS,
                        Emprunt.Statut.EN_RETARD,
                    ),
                    date_depart_prevue__lt=projet.date_fin,
                    date_retour_prevue__gt=projet.date_debut,
                )
                .select_related(
                    "utilisateur"
                )
                .first()
            )

            if conflit_emprunt:

                base.update({
                    "raison":
                        "Déjà emprunté sur cette période",

                    "conflit_emprunt":
                        str(
                            conflit_emprunt.utilisateur
                        ),

                    "conflit_debut":
                        conflit_emprunt.date_depart_prevue,

                    "conflit_fin":
                        conflit_emprunt.date_retour_prevue,
                })

                result.append(base)

                continue

            base["disponible"] = True

            result.append(base)

        return Response(result)

    # =========================================================
    # AJOUTER MATÉRIEL
    # =========================================================

    @action(
        detail=True,
        methods=["post"],
        url_path="ajouter-materiel",
    )
    def ajouter_materiel(
        self,
        request,
        pk=None,
    ):

        self._sync_project_statuses()

        projet = self.get_object()

        ids = request.data.get(
            "materiel_ids",
            [],
        )

        if not isinstance(
            ids,
            list,
        ):

            return Response(
                {
                    "detail":
                        "materiel_ids doit être une liste."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        if not ids:

            return Response(
                {
                    "detail":
                        "Aucun matériel sélectionné."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        materiels = list(
            Materiel.objects
            .filter(
                pk__in=ids,
                kit_parent__isnull=True,
            )
        )

        deja = set(
            projet.reservations
            .filter(
                statut__in=(
                    Reservation.Statut.RESERVEE,
                    Reservation.Statut.SORTIE,
                )
            )
            .values_list(
                "materiel_id",
                flat=True,
            )
        )

        erreurs = []
        a_creer = []

        for materiel in materiels:

            if materiel.pk in deja:

                continue

            if (
                materiel.statut
                == Materiel.Statut.HORS_SERVICE
            ):

                erreurs.append(
                    f"{materiel.nom} : hors service"
                )

                continue

            if (
                materiel.statut
                == Materiel.Statut.MAINTENANCE
            ):

                erreurs.append(
                    f"{materiel.nom} : en maintenance"
                )

                continue

            conflit = (
                Reservation.objects
                .filter(
                    materiel=materiel,
                    statut__in=(
                        Reservation.Statut.RESERVEE,
                        Reservation.Statut.SORTIE,
                    ),
                    date_sortie_prevue__lt=projet.date_fin,
                    date_retour_prevue__gt=projet.date_debut,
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

                erreurs.append(
                    f"{materiel.nom} : déjà réservé "
                    f"pour « {conflit.projet.nom} »"
                )

                continue

            conflit_emprunt = (
                Emprunt.objects
                .filter(
                    materiel=materiel,
                    statut__in=(
                        Emprunt.Statut.PLANIFIE,
                        Emprunt.Statut.EN_COURS,
                        Emprunt.Statut.EN_RETARD,
                    ),
                    date_depart_prevue__lt=projet.date_fin,
                    date_retour_prevue__gt=projet.date_debut,
                )
                .select_related(
                    "utilisateur"
                )
                .first()
            )

            if conflit_emprunt:

                erreurs.append(
                    f"{materiel.nom} : déjà emprunté "
                    "sur cette période"
                )

                continue

            a_creer.append(
                Reservation(
                    materiel=materiel,
                    projet=projet,
                    utilisateur=request.user,
                    date_sortie_prevue=projet.date_debut,
                    date_retour_prevue=projet.date_fin,
                )
            )

        with transaction.atomic():

            if a_creer:

                Reservation.objects.bulk_create(
                    a_creer
                )

        # =====================================================
        # IMPORTANT :
        # LE STATUT DU PROJET EST RECALCULÉ APRÈS AJOUT
        # =====================================================

        services.update_project_status(
            projet
        )

        if erreurs:

            return Response(
                {
                    "detail":
                        "Certains matériels n'ont pas pu être ajoutés.",

                    "conflits":
                        erreurs,

                    "projet":
                        self.get_serializer(
                            projet
                        ).data,
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        return Response(
            self.get_serializer(
                self.get_object()
            ).data
        )

    # =========================================================
    # KIT LIST PDF
    # =========================================================

    @action(
        detail=True,
        methods=["get"],
        url_path="kit-list",
    )
    def kit_list(
        self,
        request,
        pk=None,
    ):

        self._sync_project_statuses()

        projet = self.get_object()

        st = getSampleStyleSheet()

        buf = BytesIO()

        doc = SimpleDocTemplate(
            buf,
            pagesize=A4,
            title=f"Kit list - {projet.nom}",
        )

        loc = timezone.localtime

        story = [
            Paragraph(
                f"Kit list — {projet.nom}",
                st["Title"],
            ),

            Paragraph(
                f"Lieu : {projet.lieu or '-'} | "
                f"Du {loc(projet.date_debut):%d/%m/%Y} "
                f"au {loc(projet.date_fin):%d/%m/%Y} | "
                f"Responsable : {projet.responsable}",
                st["Normal"],
            ),

            Spacer(1, 14),
        ]

        rows = [[
            "#",
            "Matériel",
            "N° série",
            "Code",
            "Sorti",
            "Rendu",
        ]]

        reservations = (
            projet.reservations
            .exclude(
                statut=Reservation.Statut.ANNULEE
            )
            .select_related(
                "materiel"
            )
        )

        for i, reservation in enumerate(
            reservations,
            1,
        ):

            materiel = reservation.materiel

            rows.append([
                i,

                Paragraph(
                    materiel.nom,
                    st["Normal"],
                ),

                materiel.numero_serie or "",
                materiel.qr_code or "",

                (
                    "✓"
                    if reservation.date_sortie_reelle
                    else "[   ]"
                ),

                (
                    "✓"
                    if reservation.date_retour_reelle
                    else "[   ]"
                ),
            ])

        table = Table(
            rows,
            colWidths=[
                24,
                190,
                90,
                90,
                40,
                40,
            ],
            repeatRows=1,
        )

        table.setStyle(
            TableStyle([
                (
                    "BACKGROUND",
                    (0, 0),
                    (-1, 0),
                    colors.HexColor("#3949ab"),
                ),
                (
                    "TEXTCOLOR",
                    (0, 0),
                    (-1, 0),
                    colors.white,
                ),
                (
                    "GRID",
                    (0, 0),
                    (-1, -1),
                    0.4,
                    colors.grey,
                ),
                (
                    "VALIGN",
                    (0, 0),
                    (-1, -1),
                    "MIDDLE",
                ),
                (
                    "FONTSIZE",
                    (0, 0),
                    (-1, -1),
                    8,
                ),
            ])
        )

        story.append(table)

        doc.build(story)

        response = HttpResponse(
            buf.getvalue(),
            content_type="application/pdf",
        )

        response["Content-Disposition"] = (
            f'attachment; filename="kit-list-{projet.pk}.pdf"'
        )

        return response