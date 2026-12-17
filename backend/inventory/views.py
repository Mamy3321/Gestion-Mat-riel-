from io import BytesIO

from django.db import transaction
from django.http import HttpResponse
from django.shortcuts import get_object_or_404

import qrcode

from django_filters.rest_framework import DjangoFilterBackend

from rest_framework import filters, status, viewsets
from rest_framework.decorators import action
from rest_framework.parsers import (
    JSONParser,
    MultiPartParser,
    FormParser,
)
from rest_framework.response import Response

from accounts.permissions import RolePermission

# ============================================================
# SYNCHRONISATION PROJETS / MATERIELS
# ============================================================

from inventory.services import update_material_status

from .models import (
    Categorie,
    Maintenance,
    Materiel,
)

from .serializers import (
    CategorieSerializer,
    MaintenanceSerializer,
    MaterielSerializer,
    MaterielCreateSerializer,
)


# ============================================================
# CATEGORIES
# ============================================================

class CategorieViewSet(viewsets.ModelViewSet):

    queryset = Categorie.objects.all()

    serializer_class = CategorieSerializer

    permission_classes = [
        RolePermission,
    ]

    permission_map = {
        "list": "inventory.view_categorie",
        "retrieve": "inventory.view_categorie",
        "create": "inventory.add_categorie",
        "update": "inventory.change_categorie",
        "partial_update": "inventory.change_categorie",
        "destroy": "inventory.delete_categorie",
    }

    pagination_class = None


# ============================================================
# MATERIELS
# ============================================================

class MaterielViewSet(viewsets.ModelViewSet):

    queryset = (
        Materiel.objects
        .select_related(
            "categorie",
            "kit_parent",
        )
        .prefetch_related(
            "accessoires",
        )
    )

    serializer_class = MaterielSerializer

    permission_classes = [
        RolePermission,
    ]

    permission_map = {
        "list": "inventory.view_materiel",
        "retrieve": "inventory.view_materiel",
        "create": "inventory.add_materiel",
        "update": "inventory.change_materiel",
        "partial_update": "inventory.change_materiel",
        "destroy": "inventory.delete_materiel",
        "par_qr": "inventory.view_materiel",
        "qr": "inventory.view_materiel",
        "historique": "inventory.view_materiel",
        "modifier_equipement": "inventory.change_materiel",
        "ajouter_equipement": "inventory.add_materiel",
        "supprimer_equipement": "inventory.delete_materiel",
    }

    pagination_class = None

    parser_classes = [
        JSONParser,
        MultiPartParser,
        FormParser,
    ]

    filter_backends = [
        DjangoFilterBackend,
        filters.SearchFilter,
    ]

    filterset_fields = [
        "categorie",
        "statut",
        "etat",
        "kit_parent",
    ]

    search_fields = [
        "nom",
        "marque",
        "modele",
        "numero_serie",
        "qr_code",
    ]

    # ========================================================
    # SERIALIZER
    # ========================================================

    def get_serializer_class(self):
        """
        Serializer utilisé selon l'action.

        Lecture :
            MaterielSerializer

        Création / modification :
            MaterielCreateSerializer

        Cela permet notamment de modifier le statut
        depuis le formulaire d'édition.
        """

        if self.action in {
            "create",
            "update",
            "partial_update",
            "modifier_equipement",
            "ajouter_equipement",
        }:
            return MaterielCreateSerializer

        return MaterielSerializer

    # ========================================================
    # LIST
    # ========================================================

    def list(
        self,
        request,
        *args,
        **kwargs,
    ):
        """
        Synchronise automatiquement les projets et les
        matériels avant de retourner l'inventaire.
        """

        update_material_status()

        return super().list(
            request,
            *args,
            **kwargs,
        )

    # ========================================================
    # QUERYSET
    # ========================================================

    def get_queryset(self):
        """
        Retourne les matériels.

        Avec :
            ?root=true

        retourne uniquement les matériels parents.
        """

        queryset = (
            Materiel.objects
            .select_related(
                "categorie",
                "kit_parent",
            )
            .prefetch_related(
                "accessoires",
            )
        )

        # ----------------------------------------------------
        # UNIQUEMENT LES PARENTS
        # ----------------------------------------------------

        if (
            self.request.query_params.get(
                "root"
            )
            == "true"
        ):
            queryset = queryset.filter(
                kit_parent__isnull=True
            )

        return queryset

    # ========================================================
    # CREATE
    # ========================================================

    def create(
        self,
        request,
        *args,
        **kwargs,
    ):
        """
        Création normale d'un matériel parent.

        La création directe d'un équipement enfant
        est interdite.
        """

        # ----------------------------------------------------
        # INTERDIRE LA CREATION DIRECTE D'UN ENFANT
        # ----------------------------------------------------

        if request.data.get(
            "kit_parent"
        ):

            return Response(
                {
                    "detail": (
                        "Un équipement associé doit être "
                        "créé depuis son matériel parent."
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        serializer = MaterielCreateSerializer(
            data=request.data,
            context={
                "request": request,
            },
        )

        serializer.is_valid(
            raise_exception=True
        )

        # ----------------------------------------------------
        # CREATION TRANSACTIONNELLE
        # ----------------------------------------------------

        with transaction.atomic():

            materiel = serializer.save()

        # ----------------------------------------------------
        # REPONSE COMPLETE
        # ----------------------------------------------------

        output = MaterielSerializer(
            materiel,
            context={
                "request": request,
            },
        )

        return Response(
            output.data,
            status=status.HTTP_201_CREATED,
        )

    # ========================================================
    # CREATE AVEC EQUIPEMENTS
    # ========================================================

    @transaction.atomic
    @action(
        detail=False,
        methods=["post"],
        url_path="avec-equipements",
    )
    def avec_equipements(
        self,
        request,
    ):

        serializer = MaterielCreateSerializer(
            data=request.data,
            context={
                "request": request,
            },
        )

        serializer.is_valid(
            raise_exception=True
        )

        materiel = serializer.save()

        output = MaterielSerializer(
            materiel,
            context={
                "request": request,
            },
        )

        return Response(
            output.data,
            status=status.HTTP_201_CREATED,
        )

    # ========================================================
    # UPDATE PARENT
    # ========================================================

    def update(
        self,
        request,
        *args,
        **kwargs,
    ):
        """
        Modification complète d'un matériel parent.
        """

        instance = self.get_object()

        # ----------------------------------------------------
        # INTERDIRE MODIFICATION DIRECTE D'UN ENFANT
        # ----------------------------------------------------

        if instance.kit_parent_id:

            return Response(
                {
                    "detail": (
                        "Cet équipement appartient à "
                        "un matériel parent. Modifiez-le "
                        "depuis le matériel parent."
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # UTILISER EXPLICITEMENT LE SERIALIZER DE MODIFICATION
        # ----------------------------------------------------

        serializer = MaterielCreateSerializer(
            instance,
            data=request.data,
            context={
                "request": request,
            },
        )

        serializer.is_valid(
            raise_exception=True
        )

        with transaction.atomic():

            instance = serializer.save()

        instance.refresh_from_db()

        # ----------------------------------------------------
        # REPONSE AVEC LE SERIALIZER DE LECTURE
        # ----------------------------------------------------

        output = MaterielSerializer(
            instance,
            context={
                "request": request,
            },
        )

        return Response(
            output.data,
            status=status.HTTP_200_OK,
        )

    # ========================================================
    # PARTIAL UPDATE PARENT
    # ========================================================

    def partial_update(
        self,
        request,
        *args,
        **kwargs,
    ):
        """
        PATCH d'un matériel parent.

        Le statut peut être modifié ici.
        """

        instance = self.get_object()

        # ----------------------------------------------------
        # INTERDIRE PATCH DIRECT D'UN ENFANT
        # ----------------------------------------------------

        if instance.kit_parent_id:

            return Response(
                {
                    "detail": (
                        "Cet équipement appartient à "
                        "un matériel parent. Modifiez-le "
                        "depuis le matériel parent."
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # SERIALIZER DE MODIFICATION
        # ----------------------------------------------------

        serializer = MaterielCreateSerializer(
            instance,
            data=request.data,
            partial=True,
            context={
                "request": request,
            },
        )

        serializer.is_valid(
            raise_exception=True
        )

        with transaction.atomic():

            instance = serializer.save()

        instance.refresh_from_db()

        # ----------------------------------------------------
        # REPONSE COMPLETE
        # ----------------------------------------------------

        output = MaterielSerializer(
            instance,
            context={
                "request": request,
            },
        )

        return Response(
            output.data,
            status=status.HTTP_200_OK,
        )

    # ========================================================
    # MODIFIER UN EQUIPEMENT DU KIT
    # ========================================================

    @transaction.atomic
    @action(
        detail=True,
        methods=["patch"],
        url_path=(
            r"modifier-equipement/"
            r"(?P<equipment_id>[^/.]+)"
        ),
    )
    def modifier_equipement(
        self,
        request,
        pk=None,
        equipment_id=None,
    ):
        """
        Modifie un équipement appartenant à un kit.
        """

        # ----------------------------------------------------
        # RECUPERER LE PARENT
        # ----------------------------------------------------

        parent = get_object_or_404(
            Materiel.objects.select_related(
                "categorie"
            ),
            pk=pk,
        )

        # ----------------------------------------------------
        # LE PARENT DOIT ETRE UN VRAI PARENT
        # ----------------------------------------------------

        if parent.kit_parent_id:

            return Response(
                {
                    "detail": (
                        "Le matériel sélectionné "
                        "n'est pas un matériel parent."
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # RECUPERER L'ENFANT
        # ----------------------------------------------------

        equipment = get_object_or_404(
            Materiel.objects.select_related(
                "categorie",
                "kit_parent",
            ),
            pk=equipment_id,
            kit_parent=parent,
        )

        # ----------------------------------------------------
        # COPIE DES DONNEES
        # ----------------------------------------------------

        data = request.data.copy()

        # ----------------------------------------------------
        # FORCER LE PARENT
        # ----------------------------------------------------

        data["kit_parent"] = str(
            parent.pk
        )

        # ----------------------------------------------------
        # SUPPRESSION PHOTO
        # ----------------------------------------------------

        remove_photo = (
            str(
                data.get(
                    "remove_photo",
                    ""
                )
            ).lower()
            in {
                "1",
                "true",
                "yes",
                "on",
            }
        )

        data.pop(
            "remove_photo",
            None,
        )

        if remove_photo:

            if equipment.photo:

                equipment.photo.delete(
                    save=False
                )

            data.pop(
                "photo",
                None,
            )

            equipment.photo = None

        # ----------------------------------------------------
        # SERIALIZER
        # ----------------------------------------------------

        serializer = MaterielCreateSerializer(
            equipment,
            data=data,
            partial=True,
            context={
                "request": request,
            },
        )

        serializer.is_valid(
            raise_exception=True
        )

        equipment = serializer.save()

        # ----------------------------------------------------
        # REPONSE
        # ----------------------------------------------------

        output = MaterielSerializer(
            equipment,
            context={
                "request": request,
            },
        )

        return Response(
            output.data,
            status=status.HTTP_200_OK,
        )

    # ========================================================
    # AJOUTER UN EQUIPEMENT AU KIT
    # ========================================================

    @transaction.atomic
    @action(
        detail=True,
        methods=["post"],
        url_path="ajouter-equipement",
    )
    def ajouter_equipement(
        self,
        request,
        pk=None,
    ):

        # ----------------------------------------------------
        # RECUPERER LE PARENT
        # ----------------------------------------------------

        parent = get_object_or_404(
            Materiel.objects.select_related(
                "categorie"
            ),
            pk=pk,
        )

        # ----------------------------------------------------
        # VERIFIER QUE C'EST BIEN UN PARENT
        # ----------------------------------------------------

        if parent.kit_parent_id:

            return Response(
                {
                    "detail": (
                        "Le matériel sélectionné "
                        "n'est pas un matériel parent."
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # COPIE DES DONNEES
        # ----------------------------------------------------

        data = request.data.copy()

        # ----------------------------------------------------
        # FORCER LE PARENT
        # ----------------------------------------------------

        data["kit_parent"] = str(
            parent.pk
        )

        # ----------------------------------------------------
        # CREATION
        # ----------------------------------------------------

        serializer = MaterielCreateSerializer(
            data=data,
            context={
                "request": request,
            },
        )

        serializer.is_valid(
            raise_exception=True
        )

        equipment = serializer.save()

        # ----------------------------------------------------
        # REPONSE
        # ----------------------------------------------------

        output = MaterielSerializer(
            equipment,
            context={
                "request": request,
            },
        )

        return Response(
            output.data,
            status=status.HTTP_201_CREATED,
        )

    # ========================================================
    # SUPPRIMER UN EQUIPEMENT DU KIT
    # ========================================================

    @transaction.atomic
    @action(
        detail=True,
        methods=["delete"],
        url_path=(
            r"supprimer-equipement/"
            r"(?P<equipment_id>[^/.]+)"
        ),
    )
    def supprimer_equipement(
        self,
        request,
        pk=None,
        equipment_id=None,
    ):

        # ----------------------------------------------------
        # RECUPERER LE PARENT
        # ----------------------------------------------------

        parent = get_object_or_404(
            Materiel.objects.only(
                "id",
                "kit_parent",
            ),
            pk=pk,
        )

        # ----------------------------------------------------
        # VERIFIER LE PARENT
        # ----------------------------------------------------

        if parent.kit_parent_id:

            return Response(
                {
                    "detail": (
                        "Le matériel sélectionné "
                        "n'est pas un matériel parent."
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # RECUPERER L'ENFANT
        # ----------------------------------------------------

        equipment = get_object_or_404(
            Materiel,
            pk=equipment_id,
            kit_parent=parent,
        )

        # ----------------------------------------------------
        # SUPPRIMER
        # ----------------------------------------------------

        equipment.delete()

        return Response(
            {
                "detail": (
                    "Équipement supprimé avec succès."
                )
            },
            status=status.HTTP_204_NO_CONTENT,
        )

    # ========================================================
    # DELETE PARENT
    # ========================================================

    def destroy(
        self,
        request,
        *args,
        **kwargs,
    ):

        instance = self.get_object()

        # ----------------------------------------------------
        # INTERDIRE SUPPRESSION DIRECTE D'UN ENFANT
        # ----------------------------------------------------

        if instance.kit_parent_id:

            return Response(
                {
                    "detail": (
                        "Cet équipement appartient à "
                        "un matériel parent. Supprimez-le "
                        "depuis le matériel parent."
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # INTERDIRE SUPPRESSION DU PARENT AVEC ENFANTS
        # ----------------------------------------------------

        if instance.accessoires.exists():

            return Response(
                {
                    "detail": (
                        "Ce matériel possède des "
                        "équipements associés. "
                        "Supprimez d'abord ses équipements "
                        "depuis sa fiche."
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        return super().destroy(
            request,
            *args,
            **kwargs,
        )

    # ========================================================
    # RECHERCHE PAR QR
    # ========================================================

    @action(
        detail=False,
        methods=["get"],
        url_path="par-qr",
    )
    def par_qr(
        self,
        request,
    ):
        """
        Recherche d'un matériel à partir de son QR Code.
        """

        code = request.query_params.get(
            "code",
            "",
        ).strip()

        if not code:

            return Response(
                {
                    "detail": "QR Code obligatoire."
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        obj = get_object_or_404(
            self.get_queryset(),
            qr_code=code,
        )

        return Response(
            MaterielSerializer(
                obj,
                context={
                    "request": request,
                },
            ).data
        )

    # ========================================================
    # QR CODE IMAGE
    # ========================================================

    @action(
        detail=True,
        methods=["get"],
    )
    def qr(
        self,
        request,
        pk=None,
    ):
        """
        Génère l'image du QR Code du matériel.
        """

        obj = self.get_object()

        buf = BytesIO()

        qrcode.make(
            obj.qr_code
        ).save(
            buf,
            format="PNG",
        )

        return HttpResponse(
            buf.getvalue(),
            content_type="image/png",
        )

    # ========================================================
    # HISTORIQUE
    # ========================================================

    @action(
        detail=True,
        methods=["get"],
    )
    def historique(
        self,
        request,
        pk=None,
    ):

        m = self.get_object()

        reservations = [
            {
                "projet": r.projet.nom,

                "utilisateur": str(
                    r.utilisateur
                ),

                "sortie": (
                    r.date_sortie_reelle
                    or r.date_sortie_prevue
                ),

                "retour": (
                    r.date_retour_reelle
                    or r.date_retour_prevue
                ),

                "statut": r.statut,
            }

            for r in (
                m.reservations
                .select_related(
                    "projet",
                    "utilisateur",
                )[:30]
            )
        ]

        return Response(
            {
                "reservations": reservations,

                "maintenances": MaintenanceSerializer(
                    m.maintenances.all()[:30],
                    many=True,
                ).data,
            }
        )


# ============================================================
# MAINTENANCE
# ============================================================

class MaintenanceViewSet(
    viewsets.ModelViewSet
):

    queryset = (
        Maintenance.objects
        .select_related(
            "materiel"
        )
    )

    serializer_class = MaintenanceSerializer

    permission_classes = [
        RolePermission,
    ]

    permission_map = {
        "list": "inventory.view_maintenance",
        "retrieve": "inventory.view_maintenance",

        "create": "inventory.add_maintenance",
        "update": "inventory.change_maintenance",
        "partial_update": "inventory.change_maintenance",
        "destroy": "inventory.delete_maintenance",
    }

    pagination_class = None

    filter_backends = [
        DjangoFilterBackend,
        filters.SearchFilter,
    ]

    filterset_fields = [
        "materiel",
        "statut",
        "type",
    ]

    search_fields = [
        "materiel__nom",
        "materiel__marque",
        "materiel__modele",
        "description",
    ]