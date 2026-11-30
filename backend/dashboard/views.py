from datetime import timedelta

from django.db.models import Count
from django.utils import timezone

from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from inventory.models import Materiel

from emprunt.models import Emprunt
from projet.models import Projet
from reservation.models import Reservation


class DashboardView(APIView):

    permission_classes = [
        IsAuthenticated
    ]

    def get(
        self,
        request,
    ):

        now = timezone.now()
        today = timezone.localdate()

        # =====================================================
        # PERIODE
        # =====================================================

        try:

            periode = int(
                request.query_params.get(
                    "periode",
                    30,
                )
            )

        except (
            TypeError,
            ValueError,
        ):

            periode = 30

        if periode not in (
            7,
            30,
            90,
        ):

            periode = 30

        periode_end = now

        periode_start = (
            now
            - timedelta(
                days=periode
            )
        )

        previous_end = periode_start

        previous_start = (
            previous_end
            - timedelta(
                days=periode
            )
        )

        # =====================================================
        # MATÉRIELS
        # =====================================================

        mats = (
            Materiel.objects
            .filter(
                kit_parent__isnull=True
            )
            .select_related(
                "categorie"
            )
        )

        total = mats.count()

        par_statut = {
            statut: 0
            for statut, _
            in Materiel.Statut.choices
        }

        for row in (
            mats
            .values("statut")
            .annotate(
                n=Count("id")
            )
        ):

            par_statut[
                row["statut"]
            ] = row["n"]

        # =====================================================
        # CALCUL CHEVAUCHEMENT
        # =====================================================

        def overlap_hours(
            start,
            end,
            range_start,
            range_end,
        ):

            if not start or not end:
                return 0.0

            if end <= start:
                return 0.0

            start = max(
                start,
                range_start,
            )

            end = min(
                end,
                range_end,
            )

            if end <= start:
                return 0.0

            return (
                end - start
            ).total_seconds() / 3600

        # =====================================================
        # UTILISATION PAR MATÉRIEL
        # =====================================================

        def get_usage_by_material(
            range_start,
            range_end,
        ):

            usage = {
                material_id: 0.0
                for material_id in mats.values_list(
                    "id",
                    flat=True,
                )
            }

            reservations = (
                Reservation.objects
                .filter(
                    materiel__kit_parent__isnull=True,
                    date_sortie_prevue__lt=range_end,
                    date_retour_prevue__gt=range_start,
                )
                .exclude(
                    statut=Reservation.Statut.ANNULEE
                )
                .values(
                    "materiel_id",
                    "date_sortie_prevue",
                    "date_retour_prevue",
                )
            )

            for reservation in reservations:

                material_id = (
                    reservation["materiel_id"]
                )

                if material_id not in usage:
                    continue

                hours = overlap_hours(
                    reservation[
                        "date_sortie_prevue"
                    ],
                    reservation[
                        "date_retour_prevue"
                    ],
                    range_start,
                    range_end,
                )

                usage[
                    material_id
                ] += hours

            emprunts = (
                Emprunt.objects
                .filter(
                    materiel__kit_parent__isnull=True,
                    date_depart_prevue__lt=range_end,
                    date_retour_prevue__gt=range_start,
                )
                .exclude(
                    statut=Emprunt.Statut.ANNULE
                )
                .values(
                    "materiel_id",
                    "date_depart_prevue",
                    "date_retour_prevue",
                )
            )

            for emprunt in emprunts:

                material_id = (
                    emprunt["materiel_id"]
                )

                if material_id not in usage:
                    continue

                hours = overlap_hours(
                    emprunt[
                        "date_depart_prevue"
                    ],
                    emprunt[
                        "date_retour_prevue"
                    ],
                    range_start,
                    range_end,
                )

                usage[
                    material_id
                ] += hours

            return usage

        # =====================================================
        # UTILISATION ACTUELLE
        # =====================================================

        usage_current = (
            get_usage_by_material(
                periode_start,
                periode_end,
            )
        )

        total_possible_hours = (
            periode
            * 24
            * total
        )

        total_used_hours = sum(
            usage_current.values()
        )

        if total_possible_hours > 0:

            taux_utilisation = (
                total_used_hours
                / total_possible_hours
            ) * 100

        else:

            taux_utilisation = 0.0

        taux_utilisation = round(
            min(
                max(
                    taux_utilisation,
                    0,
                ),
                100,
            ),
            1,
        )

        # =====================================================
        # UTILISATION PRÉCÉDENTE
        # =====================================================

        usage_previous = (
            get_usage_by_material(
                previous_start,
                previous_end,
            )
        )

        total_previous_hours = sum(
            usage_previous.values()
        )

        previous_possible_hours = (
            periode
            * 24
            * total
        )

        if previous_possible_hours > 0:

            taux_precedent = (
                total_previous_hours
                / previous_possible_hours
            ) * 100

        else:

            taux_precedent = 0.0

        taux_precedent = round(
            min(
                max(
                    taux_precedent,
                    0,
                ),
                100,
            ),
            1,
        )

        # =====================================================
        # PLUS UTILISÉS
        # =====================================================

        plus_utilises = []

        materials_by_id = {
            material.id: material
            for material in mats
        }

        for material_id, hours in (
            usage_current.items()
        ):

            material = materials_by_id.get(
                material_id
            )

            if not material:
                continue

            utilisation = (
                hours
                / (periode * 24)
            ) * 100

            utilisation = round(
                min(
                    max(
                        utilisation,
                        0,
                    ),
                    100,
                ),
                1,
            )

            plus_utilises.append({
                "id":
                    material.id,

                "nom":
                    material.nom,

                "utilisation":
                    utilisation,

                "nombre":
                    round(
                        hours,
                        1,
                    ),
            })

        plus_utilises.sort(
            key=lambda item:
                item["utilisation"],
            reverse=True,
        )

        plus_utilises = plus_utilises[:10]

        # =====================================================
        # SÉRIE D'UTILISATION
        # =====================================================

        utilisation_serie = []

        for day_offset in range(
            periode
        ):

            day_start = (
                periode_start
                + timedelta(
                    days=day_offset
                )
            )

            day_end = (
                day_start
                + timedelta(
                    days=1
                )
            )

            daily_usage = (
                get_usage_by_material(
                    day_start,
                    day_end,
                )
            )

            used_hours = sum(
                daily_usage.values()
            )

            daily_possible_hours = (
                24
                * total
            )

            if daily_possible_hours > 0:

                daily_rate = (
                    used_hours
                    / daily_possible_hours
                ) * 100

            else:

                daily_rate = 0.0

            daily_rate = round(
                min(
                    max(
                        daily_rate,
                        0,
                    ),
                    100,
                ),
                1,
            )

            utilisation_serie.append({
                "date":
                    day_start.isoformat(),

                "valeur":
                    daily_rate,
            })

        # =====================================================
        # SORTIES
        # =====================================================

        sorties = (
            Reservation.objects
            .filter(
                statut=Reservation.Statut.SORTIE
            )
            .select_related(
                "materiel",
                "projet",
            )
        )

        # =====================================================
        # EMPRUNTS ACTIFS
        # =====================================================

        emprunts_actifs = (
            Emprunt.objects
            .filter(
                statut__in=(
                    Emprunt.Statut.EN_COURS,
                    Emprunt.Statut.EN_RETARD,
                )
            )
            .select_related(
                "materiel",
                "utilisateur",
            )
        )

        # =====================================================
        # RETARDS PROJET
        # =====================================================

        retards_projet = [

            {
                "id":
                    r.id,

                "materiel":
                    r.materiel.nom,

                "materiel_id":
                    r.materiel_id,

                "projet":
                    r.projet.nom,

                "projet_id":
                    r.projet_id,

                "emprunteur":
                    None,

                "date_sortie_prevue":
                    r.date_sortie_prevue,

                "date_retour_prevue":
                    r.date_retour_prevue,

                "type":
                    "projet",
            }

            for r in sorties.filter(
                date_retour_prevue__lt=now
            )

            if r.materiel.kit_parent_id is None
        ]

        # =====================================================
        # RETARDS EMPRUNT
        # =====================================================

        retards_emprunt = [

            {
                "id":
                    e.id,

                "materiel":
                    e.materiel.nom,

                "materiel_id":
                    e.materiel_id,

                "projet":
                    None,

                "projet_id":
                    None,

                "emprunteur":
                    str(e.utilisateur),

                "date_sortie_prevue":
                    e.date_depart_prevue,

                "date_retour_prevue":
                    e.date_retour_prevue,

                "type":
                    "emprunt",
            }

            for e in emprunts_actifs.filter(
                date_retour_prevue__lt=now
            )

            if e.materiel.kit_parent_id is None
        ]

        retards = (
            retards_projet
            +
            retards_emprunt
        )

        # =====================================================
        # RETOURS DU JOUR - PROJET
        # =====================================================

        retours_projet = [

            {
                "materiel":
                    r.materiel.nom,

                "projet":
                    r.projet.nom,

                "emprunteur":
                    None,

                "date_retour_prevue":
                    r.date_retour_prevue,

                "type":
                    "projet",
            }

            for r in (
                Reservation.objects
                .filter(
                    statut=Reservation.Statut.SORTIE,
                    date_retour_prevue__date=today,
                    materiel__kit_parent__isnull=True,
                )
                .select_related(
                    "materiel",
                    "projet",
                )
            )
        ]

        # =====================================================
        # RETOURS DU JOUR - EMPRUNT
        # =====================================================

        retours_emprunt = [

            {
                "materiel":
                    e.materiel.nom,

                "projet":
                    None,

                "emprunteur":
                    str(e.utilisateur),

                "date_retour_prevue":
                    e.date_retour_prevue,

                "type":
                    "emprunt",
            }

            for e in (
                Emprunt.objects
                .filter(
                    statut__in=(
                        Emprunt.Statut.EN_COURS,
                        Emprunt.Statut.EN_RETARD,
                    ),
                    date_retour_prevue__date=today,
                    materiel__kit_parent__isnull=True,
                )
                .select_related(
                    "materiel",
                    "utilisateur",
                )
            )
        ]

        # =====================================================
        # PROJETS À PRÉPARER
        # =====================================================

        tournages_a_preparer = (
            Projet.objects
            .filter(
                statut=Projet.Statut.PREPARATION
            )
            .order_by(
                "date_debut"
            )
        )

        # =====================================================
        # MAINTENANCE
        # =====================================================

        maintenance_en_cours = (
            Materiel.objects
            .filter(
                kit_parent__isnull=True,
                statut=Materiel.Statut.MAINTENANCE,
            )
            .select_related(
                "categorie"
            )
            .order_by(
                "nom"
            )
        )

        # =====================================================
        # RESPONSE
        # =====================================================

        return Response({

            "total":
                total,

            "par_statut":
                par_statut,

            "taux_utilisation":
                taux_utilisation,

            "taux_precedent":
                taux_precedent,

            "plus_utilises":
                plus_utilises,

            "utilisation_serie":
                utilisation_serie,

            "en_retard":
                len(retards),

            "retards":
                retards,

            "retours_du_jour":
                retours_projet
                +
                retours_emprunt,

            "sorties_a_preparer": [

                {
                    "id":
                        p.id,

                    "nom":
                        p.nom,

                    "date_debut":
                        p.date_debut,

                    "date_fin":
                        p.date_fin,

                    "lieu":
                        getattr(
                            p,
                            "lieu",
                            "",
                        ),
                }

                for p in tournages_a_preparer
            ],

            "maintenance_en_cours": [

                {
                    "id":
                        m.id,

                    "nom":
                        m.nom,

                    "categorie":
                        (
                            m.categorie.nom
                            if m.categorie
                            else ""
                        ),

                    "statut":
                        m.statut,
                }

                for m in maintenance_en_cours
            ],
        })