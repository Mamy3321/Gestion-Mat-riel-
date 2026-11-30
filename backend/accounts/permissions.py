from rest_framework.permissions import (
    SAFE_METHODS,
    BasePermission,
)

from .models import (
    User,
    UserPermissionOverride,
)


# ============================================================
# PERMISSIONS PAR DÉFAUT DES RÔLES
# ============================================================

ROLE_DEFAULT_PERMISSIONS = {
    # --------------------------------------------------------
    # ADMIN
    # --------------------------------------------------------

    User.Role.ADMIN: {
        "*",
    },

    # --------------------------------------------------------
    # ÉQUIPE
    # --------------------------------------------------------

    User.Role.EQUIPE: {
        # MATÉRIEL
        "inventory.view_materiel",
        "inventory.view_categorie",

        # PROJET
        "projet.view_projet",

        # SORTIE / ENTRÉE
        "reservation.sortie_materiel",
        "reservation.entree_materiel",

        # RÉSERVATION
        "reservation.view_reservation",

        # EMPRUNT
        "emprunt.view_emprunt",

        # MAINTENANCE
        "inventory.view_maintenance",
    },

    # --------------------------------------------------------
    # UTILISATEUR SIMPLE
    # --------------------------------------------------------

    User.Role.UTILISATEUR: set(),
}

# ============================================================
# CONVERTIR UNE PERMISSION DJANGO EN NOM
# ============================================================

def permission_name(permission):

    return (
        f"{permission.content_type.app_label}."
        f"{permission.codename}"
    )


# ============================================================
# PERMISSIONS PAR DÉFAUT
# ============================================================

def get_default_permissions(user):

    if (
        not user
        or not user.is_authenticated
    ):
        return set()

    return set(
        ROLE_DEFAULT_PERMISSIONS.get(
            getattr(user, "role", None),
            set(),
        )
    )


# ============================================================
# PERMISSIONS EFFECTIVES
# ============================================================

def get_effective_permissions(user):

    if (
        not user
        or not user.is_authenticated
    ):
        return set()

    role = getattr(
        user,
        "role",
        None,
    )

    # --------------------------------------------------------
    # ADMIN = TOUT
    # --------------------------------------------------------

    if (
        user.is_superuser
        or role == User.Role.ADMIN
    ):
        return {"*"}

    # --------------------------------------------------------
    # PERMISSIONS PAR DÉFAUT
    # --------------------------------------------------------

    permissions = get_default_permissions(
        user
    )

    # --------------------------------------------------------
    # OVERRIDES ADMIN
    # --------------------------------------------------------

    overrides = (
        UserPermissionOverride.objects
        .filter(user=user)
        .select_related(
            "permission__content_type"
        )
    )

    for override in overrides:

        name = permission_name(
            override.permission
        )

        if override.granted:

            # Permission ajoutée
            permissions.add(name)

        else:

            # Permission retirée
            permissions.discard(name)

    return permissions


# ============================================================
# VÉRIFIER UNE PERMISSION EFFECTIVE
# ============================================================

def has_effective_permission(
    user,
    permission,
):

    if (
        not user
        or not user.is_authenticated
    ):
        return False

    # --------------------------------------------------------
    # ADMIN
    # --------------------------------------------------------

    if (
        user.is_superuser
        or getattr(
            user,
            "role",
            None,
        ) == User.Role.ADMIN
    ):
        return True

    return (
        permission
        in get_effective_permissions(user)
    )


# ============================================================
# ROLE PERMISSION
# ============================================================

class RolePermission(BasePermission):

    message = (
        "Vous n'avez pas la permission "
        "d'effectuer cette opération."
    )

    def has_permission(
        self,
        request,
        view,
    ):

        user = request.user

        # ----------------------------------------------------
        # AUTHENTIFICATION
        # ----------------------------------------------------

        if (
            not user
            or not user.is_authenticated
        ):
            return False

        # ----------------------------------------------------
        # ADMIN
        # ----------------------------------------------------

        if (
            user.is_superuser
            or getattr(
                user,
                "role",
                None,
            ) == User.Role.ADMIN
        ):
            return True

        # ----------------------------------------------------
        # ACTION
        # ----------------------------------------------------

        action = getattr(
            view,
            "action",
            None,
        )

        permission_map = getattr(
            view,
            "permission_map",
            {},
        )

        permission = permission_map.get(
            action
        )

        # ----------------------------------------------------
        # PERMISSION DJANGO PAR DÉFAUT
        # ----------------------------------------------------

        if not permission:

            queryset = getattr(
                view,
                "queryset",
                None,
            )

            if queryset is not None:

                try:

                    model = queryset.model

                except AttributeError:

                    model = None

                if model:

                    app_label = (
                        model._meta.app_label
                    )

                    model_name = (
                        model._meta.model_name
                    )

                    mapping = {

                        "list":
                            "view",

                        "retrieve":
                            "view",

                        "create":
                            "add",

                        "update":
                            "change",

                        "partial_update":
                            "change",

                        "destroy":
                            "delete",
                    }

                    action_type = mapping.get(
                        action
                    )

                    if action_type:

                        permission = (
                            f"{app_label}."
                            f"{action_type}_"
                            f"{model_name}"
                        )

        # ----------------------------------------------------
        # AUCUNE PERMISSION SPÉCIFIQUE
        # ----------------------------------------------------

        if not permission:

            return (
                request.method
                in SAFE_METHODS
            )

        # ----------------------------------------------------
        # PERMISSION EFFECTIVE
        # ----------------------------------------------------

        return has_effective_permission(
            user,
            permission,
        )


# ============================================================
# ADMIN UNIQUEMENT
# ============================================================

class IsAdmin(BasePermission):

    message = (
        "Cette opération est réservée "
        "aux administrateurs."
    )

    def has_permission(
        self,
        request,
        view,
    ):

        user = request.user

        return bool(
            user
            and user.is_authenticated
            and (
                user.is_superuser
                or getattr(
                    user,
                    "role",
                    None,
                )
                == User.Role.ADMIN
            )
        )