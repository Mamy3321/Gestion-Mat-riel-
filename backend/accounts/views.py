from django.contrib.auth.models import (
    Permission,
)

from django.db.models import Q

from rest_framework import (
    status,
    viewsets,
)

from rest_framework.parsers import (
    MultiPartParser,
    FormParser,
    JSONParser,
)

from rest_framework.permissions import (
    IsAuthenticated,
)

from rest_framework.response import (
    Response,
)

from rest_framework.views import (
    APIView,
)

from rest_framework_simplejwt.views import (
    TokenObtainPairView,
)

from rest_framework.decorators import (
    action,
)

from notification.models import Notification

from .models import (
    User,
    UserPermissionOverride,
)

from .serializers import (
    LoginSerializer,
    UserSerializer,
    RegisterSerializer,
    ProfileSerializer,
    AdminUserSerializer,
)

from accounts.permissions import (
    IsAdmin,
    get_default_permissions,
    get_effective_permissions,
)


# ============================================================
# LOGIN
# ============================================================

class LoginView(
    TokenObtainPairView
):

    serializer_class = LoginSerializer


# ============================================================
# CREATION DE COMPTE
# ============================================================

class RegisterView(
    APIView
):

    permission_classes = []

    def post(
        self,
        request,
    ):

        serializer = RegisterSerializer(
            data=request.data
        )

        serializer.is_valid(
            raise_exception=True
        )

        user = serializer.save()

        return Response(
            {
                "message": (
                    "Votre compte a été créé avec succès. "
                    "Il est maintenant en attente de validation "
                    "par un administrateur."
                ),

                "user": UserSerializer(
                    user
                ).data,
            },

            status=status.HTTP_201_CREATED,
        )


# ============================================================
# UTILISATEUR CONNECTÉ
# ============================================================

class MeView(
    APIView
):

    permission_classes = [
        IsAuthenticated,
    ]

    def get(
        self,
        request,
    ):

        return Response(
            UserSerializer(
                request.user
            ).data
        )


# ============================================================
# PROFIL
# ============================================================

class ProfileView(
    APIView
):

    permission_classes = [
        IsAuthenticated,
    ]

    parser_classes = [
        MultiPartParser,
        FormParser,
        JSONParser,
    ]

    def get(
        self,
        request,
    ):

        serializer = ProfileSerializer(
            request.user
        )

        return Response(
            serializer.data,
            status=status.HTTP_200_OK,
        )

    def patch(
        self,
        request,
    ):

        serializer = ProfileSerializer(
            request.user,
            data=request.data,
            partial=True,
        )

        serializer.is_valid(
            raise_exception=True
        )

        user = serializer.save()

        return Response(
            ProfileSerializer(
                user
            ).data,
            status=status.HTTP_200_OK,
        )

    def delete(
        self,
        request,
    ):

        user = request.user

        user.delete()

        return Response(
            {
                "message":
                    "Compte supprimé avec succès."
            },
            status=status.HTTP_200_OK,
        )


# ============================================================
# CHANGEMENT DU MOT DE PASSE
# ============================================================

class ChangePasswordView(
    APIView
):

    permission_classes = [
        IsAuthenticated,
    ]

    def post(
        self,
        request,
    ):

        user = request.user

        # ----------------------------------------------------
        # RÉCUPÉRATION DES DONNÉES
        # ----------------------------------------------------

        old_password = (
            request.data.get(
                "old_password",
                "",
            )
        )

        new_password = (
            request.data.get(
                "new_password",
                "",
            )
        )

        confirm_password = (
            request.data.get(
                "confirm_password",
                "",
            )
        )

        # ----------------------------------------------------
        # ANCIEN MOT DE PASSE
        # ----------------------------------------------------

        if not old_password:

            return Response(
                {
                    "old_password":
                        (
                            "L'ancien mot de passe "
                            "est obligatoire."
                        )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # NOUVEAU MOT DE PASSE
        # ----------------------------------------------------

        if not new_password:

            return Response(
                {
                    "new_password":
                        (
                            "Le nouveau mot de passe "
                            "est obligatoire."
                        )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # CONFIRMATION
        # ----------------------------------------------------

        if not confirm_password:

            return Response(
                {
                    "confirm_password":
                        (
                            "La confirmation du mot de passe "
                            "est obligatoire."
                        )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # VÉRIFICATION ANCIEN MOT DE PASSE
        # ----------------------------------------------------

        if not user.check_password(
            old_password
        ):

            return Response(
                {
                    "old_password":
                        (
                            "L'ancien mot de passe "
                            "est incorrect."
                        )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # LONGUEUR
        # ----------------------------------------------------

        if len(new_password) < 8:

            return Response(
                {
                    "new_password":
                        (
                            "Le nouveau mot de passe doit "
                            "contenir au moins 8 caractères."
                        )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # CONFIRMATION IDENTIQUE
        # ----------------------------------------------------

        if new_password != confirm_password:

            return Response(
                {
                    "confirm_password":
                        (
                            "Les mots de passe "
                            "ne correspondent pas."
                        )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # NOUVEAU DIFFÉRENT DE L'ANCIEN
        # ----------------------------------------------------

        if user.check_password(
            new_password
        ):

            return Response(
                {
                    "new_password":
                        (
                            "Le nouveau mot de passe doit "
                            "être différent de l'ancien."
                        )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # MODIFICATION
        # ----------------------------------------------------

        user.set_password(
            new_password
        )

        user.save(
            update_fields=[
                "password",
            ]
        )

        # ----------------------------------------------------
        # RESPONSE
        # ----------------------------------------------------

        return Response(
            {
                "message":
                    "Mot de passe modifié avec succès."
            },
            status=status.HTTP_200_OK,
        )


# ============================================================
# ADMIN CHECK
# ============================================================

def is_admin(
    user
):

    return (
        user
        and user.is_authenticated
        and (
            user.is_superuser
            or user.role
            == User.Role.ADMIN
        )
    )


# ============================================================
# APPROUVER UN COMPTE
# ============================================================

class ApproveUserView(
    APIView
):

    permission_classes = [
        IsAuthenticated,
    ]

    def post(
        self,
        request,
        pk,
    ):

        # ----------------------------------------------------
        # ADMIN
        # ----------------------------------------------------

        if not is_admin(
            request.user
        ):

            return Response(
                {
                    "detail":
                        "Accès réservé aux administrateurs."
                },
                status=status.HTTP_403_FORBIDDEN,
            )

        # ----------------------------------------------------
        # UTILISATEUR
        # ----------------------------------------------------

        try:

            user = User.objects.get(
                pk=pk
            )

        except User.DoesNotExist:

            return Response(
                {
                    "detail":
                        "Utilisateur introuvable."
                },
                status=status.HTTP_404_NOT_FOUND,
            )

        # ----------------------------------------------------
        # VALIDATION
        # ----------------------------------------------------

        user.validation_status = (
            User.ValidationStatus.APPROVED
        )

        user.is_active = True

        user.save(
            update_fields=[
                "validation_status",
                "is_active",
            ]
        )

        # ----------------------------------------------------
        # IDENTIFIANT
        # ----------------------------------------------------

        identifiant = user.username

        notification, notification_created = (
            Notification.objects.get_or_create(

                utilisateur=user,

                cle=(
                    f"compte-valide-"
                    f"{user.pk}"
                ),

                defaults={

                    "titre":
                        "Compte validé",

                    "message":
                        (
                            "Votre compte a été "
                            "validé avec succès. "
                            f"Votre identifiant est : "
                            f"{identifiant}"
                        ),
                },
            )
        )

        # ----------------------------------------------------
        # RESPONSE
        # ----------------------------------------------------

        return Response(
            {
                "message":
                    "Compte validé avec succès.",

                "identifiant":
                    identifiant,

                "notification":
                    {
                        "id":
                            notification.id,

                        "titre":
                            notification.titre,

                        "message":
                            notification.message,

                        "lu":
                            notification.lu,

                        "created":
                            notification.created,
                    },

                "user":
                    AdminUserSerializer(
                        user
                    ).data,
            },

            status=status.HTTP_200_OK,
        )


# ============================================================
# REFUSER UN COMPTE
# ============================================================

class RejectUserView(
    APIView
):

    permission_classes = [
        IsAuthenticated,
    ]

    def post(
        self,
        request,
        pk,
    ):

        if not is_admin(
            request.user
        ):

            return Response(
                {
                    "detail":
                        "Accès réservé aux administrateurs."
                },
                status=status.HTTP_403_FORBIDDEN,
            )

        try:

            user = User.objects.get(
                pk=pk
            )

        except User.DoesNotExist:

            return Response(
                {
                    "detail":
                        "Utilisateur introuvable."
                },
                status=status.HTTP_404_NOT_FOUND,
            )

        # ----------------------------------------------------
        # PROTECTION ADMIN
        # ----------------------------------------------------

        if user.pk == request.user.pk:

            return Response(
                {
                    "detail":
                        (
                            "Vous ne pouvez pas "
                            "refuser votre propre compte."
                        )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # REFUS
        # ----------------------------------------------------

        user.validation_status = (
            User.ValidationStatus.REJECTED
        )

        user.is_active = False

        user.save(
            update_fields=[
                "validation_status",
                "is_active",
            ]
        )

        return Response(
            {
                "message":
                    "Compte refusé.",

                "user":
                    AdminUserSerializer(
                        user
                    ).data,
            }
        )


# ============================================================
# GESTION DES UTILISATEURS
# ============================================================

class UserViewSet(
    viewsets.ModelViewSet
):

    queryset = (
        User.objects
        .all()
        .order_by("username")
    )

    serializer_class = (
        AdminUserSerializer
    )

    permission_classes = [
        IsAuthenticated,
    ]

    pagination_class = None

    filterset_fields = [
        "role",
        "validation_status",
    ]

    search_fields = [
        "username",
        "first_name",
        "last_name",
        "email",
    ]

    # ========================================================
    # PERMISSIONS D'UN ÉQUIPE
    # ========================================================

    @action(
        detail=True,
        methods=["get"],
        url_path="permissions",
        permission_classes=[IsAdmin],
    )
    def permissions(
        self,
        request,
        pk=None,
    ):

        user = self.get_object()

        # ----------------------------------------------------
        # SEULEMENT ÉQUIPE
        # ----------------------------------------------------

        if (
            user.role
            != User.Role.EQUIPE
        ):

            return Response(
                {
                    "detail": (
                        "Les permissions "
                        "personnalisées sont réservées "
                        "aux utilisateurs ÉQUIPE."
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # DEFAULT
        # ----------------------------------------------------

        default_permissions = (
            get_default_permissions(
                user
            )
        )

        # ----------------------------------------------------
        # EFFECTIVES
        # ----------------------------------------------------

        effective_permissions = (
            get_effective_permissions(
                user
            )
        )

        # ----------------------------------------------------
        # OVERRIDES
        # ----------------------------------------------------

        overrides = (
            UserPermissionOverride.objects
            .filter(user=user)
            .select_related(
                "permission__content_type"
            )
        )

        added_permissions = set()

        removed_permissions = set()

        for override in overrides:

            name = (
                f"{override.permission.content_type.app_label}."
                f"{override.permission.codename}"
            )

            if override.granted:

                added_permissions.add(
                    name
                )

            else:

                removed_permissions.add(
                    name
                )

        # ----------------------------------------------------
        # DATA
        # ----------------------------------------------------

        data = []

        for full_name in sorted(
            effective_permissions
        ):

            if full_name == "*":
                continue

            try:

                app_label, codename = (
                    full_name.split(
                        ".",
                        1,
                    )
                )

                permission = (
                    Permission.objects
                    .select_related(
                        "content_type"
                    )
                    .get(
                        content_type__app_label=app_label,
                        codename=codename,
                    )
                )

            except (
                Permission.DoesNotExist,
                ValueError,
            ):

                continue

            data.append(
                {
                    "id":
                        permission.id,

                    "app_label":
                        permission.content_type.app_label,

                    "model":
                        permission.content_type.model,

                    "codename":
                        permission.codename,

                    "name":
                        permission.name,

                    "permission":
                        full_name,

                    "is_default":
                        (
                            full_name
                            in default_permissions
                        ),

                    "is_added":
                        (
                            full_name
                            in added_permissions
                        ),
                }
            )

        return Response(
            {
                "user_id":
                    user.id,

                "username":
                    user.username,

                "role":
                    user.role,

                "permissions":
                    data,

                "default_permissions":
                    sorted(
                        default_permissions
                    ),

                "added_permissions":
                    sorted(
                        added_permissions
                    ),

                "removed_permissions":
                    sorted(
                        removed_permissions
                    ),
            },

            status=status.HTTP_200_OK,
        )

    # ========================================================
    # MODIFIER LES PERMISSIONS
    # ========================================================

    @action(
        detail=True,
        methods=[
            "put",
            "patch",
        ],
        url_path="permissions/set",
        permission_classes=[IsAdmin],
    )
    def set_permissions(
        self,
        request,
        pk=None,
    ):

        user = self.get_object()

        # ----------------------------------------------------
        # SEULEMENT ÉQUIPE
        # ----------------------------------------------------

        if (
            user.role
            != User.Role.EQUIPE
        ):

            return Response(
                {
                    "detail": (
                        "Seuls les utilisateurs "
                        "ÉQUIPE peuvent recevoir "
                        "ces permissions."
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # DATA
        # ----------------------------------------------------

        permissions_data = (
            request.data.get(
                "permissions",
                [],
            )
        )

        if not isinstance(
            permissions_data,
            list,
        ):

            return Response(
                {
                    "permissions":
                        (
                            "Ce champ doit être "
                            "une liste."
                        )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ----------------------------------------------------
        # PERMISSIONS INTERDITES
        # ----------------------------------------------------

        forbidden = {

            "accounts.add_user",
            "accounts.change_user",
            "accounts.delete_user",
            "accounts.view_user",

            "accounts.add_userpermissionoverride",
            "accounts.change_userpermissionoverride",
            "accounts.delete_userpermissionoverride",
            "accounts.view_userpermissionoverride",

            "accounts.gerer_permissions",
        }

        # ----------------------------------------------------
        # NORMALISATION
        # ----------------------------------------------------

        requested = set()

        for value in permissions_data:

            if not isinstance(
                value,
                str,
            ):

                return Response(
                    {
                        "detail":
                            (
                                "Chaque permission doit "
                                "être une chaîne."
                            )
                    },
                    status=status.HTTP_400_BAD_REQUEST,
                )

            value = value.strip()

            if not value:
                continue

            if "." not in value:

                return Response(
                    {
                        "detail":
                            (
                                f"Permission invalide : "
                                f"{value}"
                            )
                    },
                    status=status.HTTP_400_BAD_REQUEST,
                )

            requested.add(value)

        # ----------------------------------------------------
        # PERMISSIONS DANGEREUSES
        # ----------------------------------------------------

        dangerous = (
            requested.intersection(
                forbidden
            )
        )

        if dangerous:

            return Response(
                {
                    "detail":
                        (
                            "Ces permissions ne peuvent "
                            "pas être attribuées à un ÉQUIPE."
                        ),

                    "permissions":
                        sorted(
                            dangerous
                        ),
                },

                status=status.HTTP_403_FORBIDDEN,
            )

        # ----------------------------------------------------
        # RÉCUPÉRER LES OBJETS PERMISSION
        # ----------------------------------------------------

        permission_objects = {}

        for full_name in requested:

            try:

                app_label, codename = (
                    full_name.split(
                        ".",
                        1,
                    )
                )

            except ValueError:

                return Response(
                    {
                        "detail":
                            (
                                f"Permission invalide : "
                                f"{full_name}"
                            )
                    },
                    status=status.HTTP_400_BAD_REQUEST,
                )

            try:

                permission = (
                    Permission.objects
                    .select_related(
                        "content_type"
                    )
                    .get(
                        content_type__app_label=app_label,
                        codename=codename,
                    )
                )

            except Permission.DoesNotExist:

                return Response(
                    {
                        "detail":
                            (
                                f"Permission inconnue : "
                                f"{full_name}"
                            )
                    },
                    status=status.HTTP_400_BAD_REQUEST,
                )

            permission_objects[
                full_name
            ] = permission

        # ----------------------------------------------------
        # DEFAULT ROLE ÉQUIPE
        # ----------------------------------------------------

        defaults = (
            get_default_permissions(
                user
            )
        )

        # ----------------------------------------------------
        # PERMISSIONS À GÉRER
        # ----------------------------------------------------

        managed_permissions = set(
            defaults
        )

        managed_permissions.update(
            requested
        )

        # ----------------------------------------------------
        # OVERRIDES EXISTANTS
        # ----------------------------------------------------

        existing_overrides = {

            (
                f"{override.permission.content_type.app_label}."
                f"{override.permission.codename}"
            ):
                override

            for override in (
                UserPermissionOverride.objects
                .filter(user=user)
                .select_related(
                    "permission__content_type"
                )
            )
        }

        # ----------------------------------------------------
        # CALCUL DES OVERRIDES
        # ----------------------------------------------------

        for full_name in (
            managed_permissions
        ):

            is_default = (
                full_name
                in defaults
            )

            is_requested = (
                full_name
                in requested
            )

            permission = (
                permission_objects.get(
                    full_name
                )
            )

            # ------------------------------------------------
            # Si c'est une permission default,
            # récupérer son objet Django.
            # ------------------------------------------------

            if permission is None:

                try:

                    app_label, codename = (
                        full_name.split(
                            ".",
                            1,
                        )
                    )

                    permission = (
                        Permission.objects
                        .select_related(
                            "content_type"
                        )
                        .get(
                            content_type__app_label=app_label,
                            codename=codename,
                        )
                    )

                except (
                    Permission.DoesNotExist,
                    ValueError,
                ):

                    continue

            existing = (
                existing_overrides.get(
                    full_name
                )
            )

            # ------------------------------------------------
            # DEFAULT + COCHÉ
            #
            # => aucun override nécessaire
            # ------------------------------------------------

            if (
                is_default
                and is_requested
            ):

                if existing:

                    existing.delete()

            # ------------------------------------------------
            # DEFAULT + DÉCOCHÉ
            #
            # => DENY
            # ------------------------------------------------

            elif (
                is_default
                and not is_requested
            ):

                if existing:

                    if existing.granted:

                        existing.granted = False

                        existing.save(
                            update_fields=[
                                "granted",
                                "updated_at",
                            ]
                        )

                else:

                    UserPermissionOverride.objects.create(
                        user=user,
                        permission=permission,
                        granted=False,
                    )

            # ------------------------------------------------
            # PAS DEFAULT + COCHÉ
            #
            # => GRANT
            # ------------------------------------------------

            elif (
                not is_default
                and is_requested
            ):

                if existing:

                    if not existing.granted:

                        existing.granted = True

                        existing.save(
                            update_fields=[
                                "granted",
                                "updated_at",
                            ]
                        )

                else:

                    UserPermissionOverride.objects.create(
                        user=user,
                        permission=permission,
                        granted=True,
                    )

            # ------------------------------------------------
            # PAS DEFAULT + DÉCOCHÉ
            #
            # => aucun override
            # ------------------------------------------------

            else:

                if existing:

                    existing.delete()

        # ----------------------------------------------------
        # NOUVELLES PERMISSIONS EFFECTIVES
        # ----------------------------------------------------

        effective = (
            get_effective_permissions(
                user
            )
        )

        return Response(
            {
                "detail":
                    (
                        "Permissions mises à jour "
                        "avec succès."
                    ),

                "user_id":
                    user.id,

                "username":
                    user.username,

                "role":
                    user.role,

                "permissions":
                    sorted(
                        effective
                    ),
            },

            status=status.HTTP_200_OK,
        )

    # ========================================================
    # VÉRIFICATION ADMIN
    # ========================================================

    def _check_admin(
        self,
        request,
    ):

        if not is_admin(
            request.user
        ):

            return Response(
                {
                    "detail":
                        (
                            "Accès réservé "
                            "aux administrateurs."
                        )
                },
                status=status.HTTP_403_FORBIDDEN,
            )

        return None

    # ========================================================
    # LIST
    # ========================================================

    def list(
        self,
        request,
        *args,
        **kwargs,
    ):

        error = self._check_admin(
            request
        )

        if error:

            return error

        return super().list(
            request,
            *args,
            **kwargs,
        )

    # ========================================================
    # RETRIEVE
    # ========================================================

    def retrieve(
        self,
        request,
        *args,
        **kwargs,
    ):

        error = self._check_admin(
            request
        )

        if error:

            return error

        return super().retrieve(
            request,
            *args,
            **kwargs,
        )

    # ========================================================
    # UPDATE
    # ========================================================

    def update(
        self,
        request,
        *args,
        **kwargs,
    ):

        error = self._check_admin(
            request
        )

        if error:

            return error

        user = self.get_object()

        # ----------------------------------------------------
        # PROTECTION DE SON PROPRE COMPTE ADMIN
        # ----------------------------------------------------

        if user.pk == request.user.pk:

            new_role = request.data.get(
                "role"
            )

            if (
                new_role
                and new_role
                != User.Role.ADMIN
            ):

                return Response(
                    {
                        "detail":
                            (
                                "Vous ne pouvez pas "
                                "retirer votre propre "
                                "rôle Admin."
                            )
                    },
                    status=status.HTTP_400_BAD_REQUEST,
                )

        return super().update(
            request,
            *args,
            **kwargs,
        )

    # ========================================================
    # PARTIAL UPDATE
    # ========================================================

    def partial_update(
        self,
        request,
        *args,
        **kwargs,
    ):

        error = self._check_admin(
            request
        )

        if error:

            return error

        user = self.get_object()

        # ----------------------------------------------------
        # PROTECTION DE SON PROPRE COMPTE ADMIN
        # ----------------------------------------------------

        if user.pk == request.user.pk:

            new_role = request.data.get(
                "role"
            )

            if (
                new_role
                and new_role
                != User.Role.ADMIN
            ):

                return Response(
                    {
                        "detail":
                            (
                                "Vous ne pouvez pas "
                                "retirer votre propre "
                                "rôle Admin."
                            )
                    },
                    status=status.HTTP_400_BAD_REQUEST,
                )

        return super().partial_update(
            request,
            *args,
            **kwargs,
        )

    # ========================================================
    # DELETE
    # ========================================================

    def destroy(
        self,
        request,
        *args,
        **kwargs,
    ):

        error = self._check_admin(
            request
        )

        if error:

            return error

        user = self.get_object()

        if user.pk == request.user.pk:

            return Response(
                {
                    "detail":
                        (
                            "Vous ne pouvez pas "
                            "supprimer votre propre "
                            "compte depuis cette interface."
                        )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        user.delete()

        return Response(
            {
                "message":
                    (
                        "Utilisateur supprimé "
                        "avec succès."
                    )
            },
            status=status.HTTP_200_OK,
        )

    # ========================================================
    # CREATE INTERDIT
    # ========================================================

    def create(
        self,
        request,
        *args,
        **kwargs,
    ):

        return Response(
            {
                "detail":
                    (
                        "La création des comptes "
                        "se fait via l'inscription."
                    )
            },
            status=status.HTTP_405_METHOD_NOT_ALLOWED,
        )