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

        Exemple :

            Projet :
                16/10/2026 -> 17/10/2026

            Aujourd'hui :
                16/10/2026

            Projet :
                preparation -> en_cours

            Matériel réservé :
                dispo -> tournage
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

        Par défaut :
            tous les matériels sont accessibles.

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

        Pour créer un enfant :
            POST /avec-equipements/

        ou :
            POST /<parent_id>/ajouter-equipement/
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
        Modification d'un matériel parent.

        Un équipement enfant ne peut pas être modifié
        directement avec le CRUD général.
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
        # UPDATE DU PARENT
        # ----------------------------------------------------

        response = super().update(
            request,
            *args,
            **kwargs,
        )

        instance.refresh_from_db()

        # ----------------------------------------------------
        # AUCUNE PROPAGATION DU STATUT
        # ----------------------------------------------------

        serializer = MaterielSerializer(
            instance,
            context={
                "request": request,
            },
        )

        return Response(
            serializer.data,
            status=response.status_code,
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

        Les équipements enfants utilisent leurs propres
        endpoints de modification.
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
        # PATCH DU PARENT
        # ----------------------------------------------------

        response = super().partial_update(
            request,
            *args,
            **kwargs,
        )

        instance.refresh_from_db()

        serializer = MaterielSerializer(
            instance,
            context={
                "request": request,
            },
        )

        return Response(
            serializer.data,
            status=response.status_code,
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

        URL :

            PATCH
            /api/materials/<parent_id>/
            modifier-equipement/<equipment_id>/

        Exemple :

            PATCH
            /api/materials/15/
            modifier-equipement/21/

        Le matériel 15 est le parent.
        Le matériel 21 est son équipement.

        Cette route permet :
            - nom
            - catégorie
            - marque
            - modèle
            - numéro de série
            - état
            - photo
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
        #
        # IMPORTANT :
        # on vérifie que l'enfant appartient
        # réellement à CE parent.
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
        # EMPECHER LE CHANGEMENT DE PARENT
        # ----------------------------------------------------

        data["kit_parent"] = str(
            parent.pk
        )

        # ----------------------------------------------------
        # SUPPRESSION EXPLICITE DE LA PHOTO
        #
        # Frontend :
        #
        #     remove_photo=true
        #
        # Si true :
        #     suppression du fichier photo.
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

        # Ne pas envoyer remove_photo au serializer.
        data.pop(
            "remove_photo",
            None,
        )

        # ----------------------------------------------------
        # SI SUPPRESSION PHOTO
        # ----------------------------------------------------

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

        # ----------------------------------------------------
        # SAUVEGARDE
        # ----------------------------------------------------

        equipment = serializer.save()

        # ----------------------------------------------------
        # REPONSE COMPLETE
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
        """
        Ajoute un nouvel équipement à un kit existant.

        URL :

            POST
            /api/materials/<parent_id>/
            ajouter-equipement/

        Exemple :

            POST
            /api/materials/15/
            ajouter-equipement/

        Le champ kit_parent envoyé par le frontend
        est automatiquement remplacé par le parent
        sélectionné dans l'URL.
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
        #
        # IMPORTANT :
        # kit_parent=parent garantit que l'on ne peut
        # pas supprimer un enfant d'un autre kit.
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
            self.get_serializer(obj).data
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