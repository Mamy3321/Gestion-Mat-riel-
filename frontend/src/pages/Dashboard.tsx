import {
  useCallback,
  useEffect,
  useMemo,
  useState,
} from "react";
import {
  api,
  apiError,
  endpoints,
} from "../api/api";

import "../css/dashboard.css";

/* =========================================================
   TYPES — REFERENCE
========================================================= */

type StatutKey =
  | "disponible"
  | "tournage"
  | "emprunte"
  | "maintenance"
  | "hors_service";

type Periode = 7 | 30 | 90;

type MouvementStatut =
  | "retard"
  | "aujourdhui"
  | "a_preparer";

type Retour = {
  id: number;
  materiel?: string;
  utilisateur?: string;
  date_retour?: string;
};

type Mouvement = {
  id: number;
  materiel?: string;
  utilisateur?: string;
  date?: string;
  statut?: MouvementStatut;
  projet?: string;
  lieu?: string;
};

type ProjetDashboard = {
  id: number;
  nom?: string;
  date_debut?: string;
  date_fin?: string;
  lieu?: string;
  statut?:
    | "preparation"
    | "en_cours"
    | "termine"
    | "annule";
};

type DashboardData = {
  /*
   * Nouveau statut officiel :
   * "disponible"
   *
   * "dispo" est conservé uniquement
   * pour compatibilité avec d'anciennes
   * réponses du backend.
   */
  par_statut?: Partial<
    Record<
      StatutKey | "dispo",
      number
    >
  >;

  total?: number;

  valeur_totale?: number;

  amortis?: number;

  taux_utilisation?: number;

  taux_precedent?: number;

  retards?: number;

  retours_du_jour?: Retour[];

  mouvements?: Mouvement[];

  projets?: ProjetDashboard[];

  plus_utilises?: Array<{
    nom?: string;
    utilisation?: number;
    nombre?: number;
  }>;

  utilisation_serie?: Array<{
    date?: string;
    valeur?: number;
  }>;
};

/* =========================================================
   STATUTS — REFERENCE
========================================================= */

const STATUTS: Array<{
  key: StatutKey;
  label: string;
  color: string;
}> = [
  {
    key: "disponible",
    label: "Disponible",
    color: "#2E9E5B",
  },
  {
    key: "tournage",
    label: "En tournage",
    color: "#2F6FDE",
  },
  {
    key: "emprunte",
    label: "Emprunté",
    color: "#7B4FD6",
  },
  {
    key: "maintenance",
    label: "Maintenance",
    color: "#F08A24",
  },
  {
    key: "hors_service",
    label: "Hors service",
    color: "#D64545",
  },
];

/* =========================================================
   HELPERS — REFERENCE
========================================================= */

function capitalize(value: string): string {
  if (!value) return "";

  return (
    value.charAt(0).toUpperCase() +
    value.slice(1)
  );
}

function fmtWhen(value?: string): string {
  if (!value) return "—";

  const date = new Date(value);

  if (Number.isNaN(date.getTime())) {
    return "—";
  }

  return date.toLocaleDateString("fr-FR", {
    day: "numeric",
    month: "short",
  });
}

/* =========================================================
   BADGE
========================================================= */

function badgeFor(
  statut?: MouvementStatut,
) {
  if (statut === "retard") {
    return {
      label: "En retard",
      className:
        "dash-badge dash-badge-danger",
    };
  }

  if (statut === "aujourdhui") {
    return {
      label: "Aujourd'hui",
      className:
        "dash-badge dash-badge-warning",
    };
  }

  return {
    label: "À préparer",
    className:
      "dash-badge dash-badge-blue",
  };
}

/* =========================================================
   MOVEMENTS
========================================================= */

function buildMovements(
  data: DashboardData,
): Mouvement[] {
  const mouvements: Mouvement[] = [];

  /*
   * Projets / tournages à préparer
   *
   * IMPORTANT :
   * Le statut du projet est la référence.
   *
   * Un projet reste dans "Mouvements à suivre"
   * tant qu'il est encore en préparation,
   * même si la date de début est déjà passée.
   *
   * Cela permet notamment de conserver un projet
   * visible lorsque la date est arrivée mais que
   * le matériel n'est pas encore entièrement sorti.
   */
  if (Array.isArray(data.projets)) {
    data.projets.forEach((projet) => {
      if (
        projet.statut !==
        "preparation"
      ) {
        return;
      }

      mouvements.push({
        id: projet.id,
        projet: projet.nom,
        lieu: projet.lieu,
        date: projet.date_debut,
        statut: "a_preparer",
      });
    });
  }

  /*
   * Si le backend fournit directement
   * des mouvements, on les ajoute également.
   */
  if (Array.isArray(data.mouvements)) {
    mouvements.push(...data.mouvements);
  }

  return mouvements;
}

/* =========================================================
   ICONS — REFERENCE
========================================================= */

function Icon({
  name,
}: {
  name:
    | "calendar"
    | "alert"
    | "arrow"
    | "box"
    | "clock";
}) {
  if (name === "calendar") {
    return (
      <svg
        viewBox="0 0 24 24"
        aria-hidden="true"
      >
        <rect
          x="3"
          y="4"
          width="18"
          height="17"
          rx="2"
        />
        <path d="M16 2v4M8 2v4M3 10h18" />
      </svg>
    );
  }

  if (name === "alert") {
    return (
      <svg
        viewBox="0 0 24 24"
        aria-hidden="true"
      >
        <path d="M12 3L2.5 20h19L12 3z" />
        <path d="M12 9v5M12 17h.01" />
      </svg>
    );
  }

  if (name === "arrow") {
    return (
      <svg
        viewBox="0 0 24 24"
        aria-hidden="true"
      >
        <path d="M5 12h14M13 6l6 6-6 6" />
      </svg>
    );
  }

  if (name === "clock") {
    return (
      <svg
        viewBox="0 0 24 24"
        aria-hidden="true"
      >
        <circle
          cx="12"
          cy="12"
          r="9"
        />
        <path d="M12 7v5l3 2" />
      </svg>
    );
  }

  return (
    <svg
      viewBox="0 0 24 24"
      aria-hidden="true"
    >
      <rect
        x="4"
        y="4"
        width="16"
        height="16"
        rx="2"
      />
      <path d="M8 8h8M8 12h8M8 16h5" />
    </svg>
  );
}

/* =========================================================
   DONUT CHART — REFERENCE
========================================================= */

function DonutChart({
  counts,
  total,
}: {
  counts: Record<StatutKey, number>;
  total: number;
}) {
  const radius = 76;

  const circumference =
    2 * Math.PI * radius;

  let offset = 0;

  const segments = STATUTS.map(
    (status) => {
      const value =
        counts[status.key];

      const percentage =
        total > 0
          ? value / total
          : 0;

      const length =
        percentage *
        circumference;

      const segment = {
        ...status,
        value,
        length,
        offset,
      };

      offset += length;

      return segment;
    },
  );

  return (
    <div className="dash-donut-wrap">
      <svg
        className="dash-donut"
        viewBox="0 0 200 200"
      >
        <circle
          cx="100"
          cy="100"
          r={radius}
          fill="none"
          stroke="var(--dash-donut-bg)"
          strokeWidth="28"
        />

        {segments.map(
          (segment) => (
            <circle
              key={segment.key}
              cx="100"
              cy="100"
              r={radius}
              fill="none"
              stroke={segment.color}
              strokeWidth="28"
              strokeDasharray={`${segment.length} ${circumference}`}
              strokeDashoffset={
                -segment.offset
              }
              transform="rotate(-90 100 100)"
            />
          ),
        )}

        <text
          x="100"
          y="96"
          textAnchor="middle"
          className="dash-donut-number"
        >
          {total}
        </text>

        <text
          x="100"
          y="119"
          textAnchor="middle"
          className="dash-donut-label"
        >
          équipements
        </text>
      </svg>
    </div>
  );
}

/* =========================================================
   LINE CHART — REFERENCE
========================================================= */

function LineChart({
  values,
}: {
  values: Array<{
    date?: string;
    valeur?: number;
  }>;
}) {
  const width = 620;
  const height = 210;
  const paddingX = 10;
  const paddingY = 18;

  if (!values.length) {
    return (
      <div className="dash-chart-empty">
        Aucune donnée disponible
      </div>
    );
  }

  const numbers = values.map(
    (item) =>
      Number(item.valeur ?? 0),
  );

  const max = Math.max(
    ...numbers,
    1,
  );

  const min = Math.min(
    ...numbers,
    0,
  );

  const range =
    max - min || 1;

  const points = values.map(
    (item, index) => {
      const x =
        paddingX +
        (index /
          Math.max(
            values.length - 1,
            1,
          )) *
          (width -
            paddingX * 2);

      const y =
        height -
        paddingY -
        ((Number(
          item.valeur ?? 0,
        ) -
          min) /
          range) *
          (height -
            paddingY * 2);

      return {
        x,
        y,
      };
    },
  );

  const path = points
    .map(
      (point, index) =>
        `${index === 0 ? "M" : "L"} ${point.x} ${point.y}`,
    )
    .join(" ");

  const areaPath = `${path} L ${
    width - paddingX
  } ${
    height - paddingY
  } L ${paddingX} ${
    height - paddingY
  } Z`;

  return (
    <svg
      className="dash-line-chart"
      viewBox={`0 0 ${width} ${height}`}
      preserveAspectRatio="none"
    >
      <defs>
        <linearGradient
          id="dashChartGradient"
          x1="0"
          x2="0"
          y1="0"
          y2="1"
        >
          <stop
            offset="0%"
            stopOpacity="0.24"
          />

          <stop
            offset="100%"
            stopOpacity="0"
          />
        </linearGradient>
      </defs>

      <path
        d={areaPath}
        fill="url(#dashChartGradient)"
      />

      <path
        d={path}
        fill="none"
        stroke="var(--dash-purple)"
        strokeWidth="3"
        strokeLinecap="round"
        strokeLinejoin="round"
      />

      {points.map(
        (point, index) => (
          <circle
            key={index}
            cx={point.x}
            cy={point.y}
            r="4"
            fill="var(--dash-card)"
            stroke="var(--dash-purple)"
            strokeWidth="2"
          />
        ),
      )}
    </svg>
  );
}

/* =========================================================
   DASHBOARD
========================================================= */

export default function Dashboard() {
  const [
    data,
    setData,
  ] = useState<DashboardData | null>(
    null,
  );

  const [
    loading,
    setLoading,
  ] = useState(true);

  const [
    error,
    setError,
  ] = useState("");

  const [
    periode,
    setPeriode,
  ] = useState<Periode>(30);

  /* =======================================================
     LOAD
  ======================================================= */

  const loadDashboard =
    useCallback(async () => {
      setLoading(true);
      setError("");

      try {
        const [
          dashboardResponse,
          projetsResponse,
        ] = await Promise.all([
          api.get(
            `${endpoints.dashboard}?periode=${periode}`,
          ),
          api.get(
            endpoints.projects,
          ),
        ]);

        const projetsData =
          Array.isArray(
            projetsResponse.data,
          )
            ? projetsResponse.data
            : (
                projetsResponse.data as {
                  results?: ProjetDashboard[];
                }
              )?.results ?? [];

        setData({
          ...(dashboardResponse.data as DashboardData),
          projets:
            projetsData as ProjetDashboard[],
        });
      } catch (err) {
        setError(
          apiError(
            err,
            "Impossible de charger le tableau de bord.",
          ),
        );
      } finally {
        setLoading(false);
      }
    }, [periode]);

  useEffect(() => {
    void loadDashboard();
  }, [loadDashboard]);

  /* =======================================================
     COUNTS
  ======================================================= */

  const counts =
    useMemo<
      Record<StatutKey, number>
    >(() => {
      const source =
        data?.par_statut;

      /*
       * "disponible" est maintenant
       * le statut officiel.
       *
       * "dispo" reste accepté en fallback
       * pour les anciennes réponses.
       */
      return {
        disponible: Number(
          source?.disponible ??
            source?.dispo ??
            0,
        ),

        tournage: Number(
          source?.tournage ?? 0,
        ),

        emprunte: Number(
          source?.emprunte ?? 0,
        ),

        maintenance: Number(
          source?.maintenance ?? 0,
        ),

        hors_service:
          Number(
            source?.hors_service ??
              0,
          ),
      };
    }, [data]);

  /* =======================================================
     TOTAL
  ======================================================= */

  const total =
    Number(data?.total ?? 0);

  /* =======================================================
     UTILISATION
  ======================================================= */

  const tauxUtilisation =
    Number(
      data?.taux_utilisation ??
        0,
    );

  const tauxPrecedent =
    Number(
      data?.taux_precedent ??
        0,
    );

  const variation =
    tauxUtilisation -
    tauxPrecedent;

  /* =======================================================
     MOVEMENTS
  ======================================================= */

  const mouvements =
    useMemo(
      () =>
        buildMovements(
          data ?? {},
        ),
      [data],
    );

  /* =======================================================
     LOADING
  ======================================================= */

  if (loading && !data) {
    return (
      <main className="dash-page">
        <div className="dash-loading">
          <div className="dash-spinner" />

          <span>
            Chargement du tableau de bord…
          </span>
        </div>
      </main>
    );
  }

  /* =======================================================
     ERROR
  ======================================================= */

  if (error && !data) {
    return (
      <main className="dash-page">
        <div className="dash-error">
          <Icon name="alert" />

          <h2>
            Impossible de charger le
            tableau de bord
          </h2>

          <p>{error}</p>

          <button
            type="button"
            onClick={() =>
              void loadDashboard()
            }
          >
            Réessayer
          </button>
        </div>
      </main>
    );
  }

  /* =======================================================
     RENDER
  ======================================================= */

  return (
    <main className="dash-page">
      {/* HEADER */}

      <header className="dash-header">
        <div>
          <h1>
            Tableau de bord
          </h1>

          <p>
            {capitalize(
              new Date().toLocaleDateString(
                "fr-FR",
                {
                  weekday:
                    "long",
                  day: "numeric",
                  month: "long",
                  year: "numeric",
                },
              ),
            )}
          </p>
        </div>

        <div className="dash-header-update">
          <span className="dash-update-dot" />

          <span>
            {loading
              ? "Mise à jour…"
              : "Données mises à jour"}
          </span>
        </div>
      </header>

      {/* ALERT */}

      {Number(
        data?.retards ?? 0,
      ) > 0 && (
        <div className="dash-alert">
          <div className="dash-alert-icon">
            <Icon name="alert" />
          </div>

          <div className="dash-alert-content">
            <strong>
              {data?.retards} retour
              {Number(
                data?.retards ?? 0,
              ) > 1
                ? "s"
                : ""}{" "}
              en retard
            </strong>

            <span>
              Des équipements doivent être
              retournés.
            </span>
          </div>

          <a href="/emprunts">
            Voir les emprunts
            <Icon name="arrow" />
          </a>
        </div>
      )}

      {/* =================================================
          TOP ROW
      ================================================= */}

      <section className="dash-grid-top">
        {/* PARC */}

        <article className="dash-card dash-fleet">
          <div className="dash-card-head">
            <div>
              <h2>
                Parc de matériel
              </h2>

              <p>
                Répartition actuelle
              </p>
            </div>
          </div>

          <div className="dash-fleet-body">
            <DonutChart
              counts={counts}
              total={total}
            />

            <div className="dash-legend">
              {STATUTS.map(
                (status) => {
                  const value =
                    counts[status.key];

                  const percentage =
                    total > 0
                      ? Math.round(
                          (value /
                            total) *
                            100,
                        )
                      : 0;

                  return (
                    <div
                      className="dash-legend-row"
                      key={
                        status.key
                      }
                    >
                      <span
                        className="dash-legend-color"
                        style={{
                          backgroundColor:
                            status.color,
                        }}
                      />

                      <span className="dash-legend-name">
                        {
                          status.label
                        }
                      </span>

                      <strong>
                        {value}
                      </strong>

                      <span className="dash-legend-percent">
                        {percentage}%
                      </span>
                    </div>
                  );
                },
              )}
            </div>
          </div>
        </article>

        {/* UTILISATION */}

        <article className="dash-card dash-usage">
          <div className="dash-card-head">
            <div>
              <h2>
                Utilisation du parc
              </h2>

              <p>
                Évolution du taux d'utilisation
              </p>
            </div>

            <div className="dash-periods">
              {(
                [7, 30, 90] as Periode[]
              ).map(
                (period) => (
                  <button
                    key={period}
                    type="button"
                    className={
                      periode ===
                      period
                        ? "active"
                        : ""
                    }
                    onClick={() =>
                      setPeriode(
                        period,
                      )
                    }
                  >
                    {period} j
                  </button>
                ),
              )}
            </div>
          </div>

          <div className="dash-usage-kpi">
            <strong>
              {tauxUtilisation}%
            </strong>

            <span
              className={
                variation >= 0
                  ? "positive"
                  : "negative"
              }
            >
              {variation >= 0
                ? "↑"
                : "↓"}{" "}
              {Math.abs(
                variation,
              ).toFixed(1)}
              %
            </span>

            <small>
              vs période précédente
            </small>
          </div>

          <div className="dash-chart">
            <LineChart
              values={
                data?.utilisation_serie ??
                []
              }
            />
          </div>

          <div className="dash-chart-labels">
            <span>
              {periode} derniers jours
            </span>

            <span>
              Aujourd'hui
            </span>
          </div>
        </article>

        {/* PLUS UTILISES */}

        <article className="dash-card dash-most-used">
          <div className="dash-card-head">
            <div>
              <h2>
                Les plus utilisés
              </h2>

              <p>
                Équipements les plus sollicités
              </p>
            </div>
          </div>

          <div className="dash-ranking">
            {(
              data?.plus_utilises ??
              []
            )
              .slice(0, 5)
              .map(
                (
                  item,
                  index,
                ) => (
                  <div
                    className="dash-ranking-row"
                    key={`${item.nom}-${index}`}
                  >
                    <span className="dash-ranking-number">
                      {index +
                        1}
                    </span>

                    <div className="dash-ranking-info">
                      <strong>
                        {item.nom ??
                          "—"}
                      </strong>

                      <div className="dash-ranking-bar">
                        <span
                          style={{
                            width: `${Math.min(
                              Number(
                                item.utilisation ??
                                  item.nombre ??
                                  0,
                              ),
                              100,
                            )}%`,
                          }}
                        />
                      </div>
                    </div>

                    <strong className="dash-ranking-value">
                      {Number(
                        item.utilisation ??
                          item.nombre ??
                          0,
                      )}
                      %
                    </strong>
                  </div>
                ),
              )}

            {(
              data?.plus_utilises ??
              []
            ).length === 0 && (
              <div className="dash-empty">
                Aucune donnée disponible.
              </div>
            )}
          </div>
        </article>
      </section>

      {/* =================================================
          MOVEMENTS
      ================================================= */}

      <section className="dash-card dash-movements">
        <div className="dash-card-head">
          <div>
            <h2>
              Mouvements à suivre
            </h2>

            <p>
              Projets / tournages en préparation
            </p>
          </div>
        </div>

        <div className="dash-table-wrap">
          <table className="dash-table">
            <thead>
              <tr>
                <th style={{ paddingLeft: "60px" }}>
                  Projet / Tournage
                </th>

                <th>
                  Lieu
                </th>

                <th>
                  Date
                </th>

                <th>
                  Statut
                </th>

                <th />
              </tr>
            </thead>

            <tbody>
              {mouvements
                .slice(0, 2)
                .map(
                  (movement) => {
                    const badge =
                      badgeFor(
                        movement.statut,
                      );

                    return (
                      <tr
                        key={
                          movement.id
                        }
                      >
                        <td
                          style={{
                            paddingLeft:
                              "100px",
                          }}
                        >
                          <strong>
                            {movement.projet ??
                              movement.materiel ??
                              "—"}
                          </strong>
                        </td>

                        <td>
                          {movement.lieu ??
                            movement.utilisateur ??
                            "—"}
                        </td>

                        <td>
                          {fmtWhen(
                            movement.date,
                          )}
                        </td>

                        <td>
                          <span
                            className={
                              badge.className
                            }
                          >
                            {badge.label}
                          </span>
                        </td>

                        <td>
                          <a
                            // href={`/projets/${movement.id}`}
                            // className="dash-movement-arrow"
                            // aria-label={`Voir ${movement.projet ?? "le projet"}`}
                            // title="Voir l'événement"
                          >
                            {/* <Icon name="arrow" /> */}
                          </a>
                        </td>
                      </tr>
                    );
                  },
                )}

              {mouvements.length ===
                0 && (
                <tr>
                  <td
                    colSpan={5}
                    className="dash-table-empty"
                  >
                    Aucun projet / tournage
                    en préparation.
                  </td>
                </tr>
              )}
            </tbody>
          </table>
        </div>
      </section>
    </main>
  );
}