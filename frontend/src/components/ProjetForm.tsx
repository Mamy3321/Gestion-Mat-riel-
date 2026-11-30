import {
  type FormEvent,
  useEffect,
  useState,
} from "react";

import {
  X,
} from "lucide-react";

import api, {
  apiError,
  endpoints,
} from "../api/api";

import type { Projet } from "../types";

import {
  Button,
} from "./UI";


/* ============================================================
   TYPES
   ============================================================ */

export type ProjetFormData = {
  nom: string;
  date_debut: string;
  date_fin: string;
  lieu: string;
};

type FieldErrors = {
  nom?: string;
  date_debut?: string;
  date_fin?: string;
};

type ProjetFormProps = {
  open: boolean;
  editing: Projet | null;
  onClose: () => void;
  onSuccess: (
    message: string,
  ) => void;
  onError: (
    message: string,
  ) => void;
};


/* ============================================================
   FORMULAIRE VIDE
   ============================================================ */

const emptyForm: ProjetFormData = {
  nom: "",
  date_debut: "",
  date_fin: "",
  lieu: "",
};


/* ============================================================
   DATE API -> INPUT
   ============================================================ */

function toInputDate(
  value?: string,
): string {
  if (!value) {
    return "";
  }

  const match = value.match(
    /^(\d{4})-(\d{2})-(\d{2})/,
  );

  if (match) {
    return `${match[1]}-${match[2]}-${match[3]}`;
  }

  const date = new Date(value);

  if (Number.isNaN(date.getTime())) {
    return "";
  }

  const year = date.getFullYear();

  const month = String(
    date.getMonth() + 1,
  ).padStart(2, "0");

  const day = String(
    date.getDate(),
  ).padStart(2, "0");

  return `${year}-${month}-${day}`;
}


/* ============================================================
   INPUT -> API DATE
   ============================================================ */

function toApiDate(
  value: string,
  endOfDay = false,
): string {
  if (!value) {
    return "";
  }

  return endOfDay
    ? `${value}T23:59:59`
    : `${value}T00:00:00`;
}


/* ============================================================
   COMPONENT
   ============================================================ */

export default function ProjetForm({
  open,
  editing,
  onClose,
  onSuccess,
  onError,
}: ProjetFormProps) {

  /* ==========================================================
     STATE
     ========================================================== */

  const [form, setForm] =
    useState<ProjetFormData>(
      emptyForm,
    );

  const [fieldErrors, setFieldErrors] =
    useState<FieldErrors>({});

  const [formLoading, setFormLoading] =
    useState(false);


  /* ==========================================================
     INITIALISATION CREATE / EDIT
     ========================================================== */

  useEffect(() => {
    if (!open) {
      return;
    }

    if (editing) {
      setForm({
        nom: editing.nom || "",

        date_debut:
          toInputDate(
            editing.date_debut,
          ),

        date_fin:
          toInputDate(
            editing.date_fin,
          ),

        lieu: editing.lieu || "",
      });
    } else {
      setForm({
        ...emptyForm,
      });
    }

    setFieldErrors({});
  }, [
    open,
    editing,
  ]);


  /* ==========================================================
     CLOSE
     ========================================================== */

  function handleClose() {
    if (formLoading) {
      return;
    }

    setFieldErrors({});

    setForm({
      ...emptyForm,
    });

    onClose();
  }


  /* ==========================================================
     UPDATE FIELD
     ========================================================== */

  function updateField(
    field:
      | "nom"
      | "date_debut"
      | "date_fin"
      | "lieu",
    value: string,
  ) {
    setForm(
      (current) => ({
        ...current,
        [field]: value,
      }),
    );

    setFieldErrors(
      (current) => ({
        ...current,
        [field]: undefined,
      }),
    );
  }


  /* ==========================================================
     VALIDATION
     ========================================================== */

  function validate(): boolean {
    const errors: FieldErrors = {};

    /* --------------------------------------------------------
       NOM
       -------------------------------------------------------- */

    if (!form.nom.trim()) {
      errors.nom =
        "Le nom du projet est obligatoire.";
    }


    /* --------------------------------------------------------
       DATE DEBUT
       -------------------------------------------------------- */

    if (!form.date_debut) {
      errors.date_debut =
        "La date de début est obligatoire.";
    }


    /* --------------------------------------------------------
       DATE FIN
       -------------------------------------------------------- */

    if (!form.date_fin) {
      errors.date_fin =
        "La date de fin est obligatoire.";
    }


    /* --------------------------------------------------------
       DATES
       -------------------------------------------------------- */

    if (
      form.date_debut &&
      form.date_fin &&
      form.date_fin <
        form.date_debut
    ) {
      errors.date_fin =
        "La date de fin doit être égale ou postérieure à la date de début.";
    }


    setFieldErrors(errors);

    return (
      Object.keys(errors).length === 0
    );
  }


  /* ==========================================================
     SUBMIT
     ========================================================== */

  async function submit(
    event: FormEvent<HTMLFormElement>,
  ) {
    event.preventDefault();

    if (formLoading) {
      return;
    }

    if (!validate()) {
      return;
    }


    /* ========================================================
       PAYLOAD
       ======================================================== */

    const payload = {
      nom: form.nom.trim(),

      lieu: form.lieu.trim(),

      date_debut:
        toApiDate(
          form.date_debut,
          false,
        ),

      date_fin:
        toApiDate(
          form.date_fin,
          true,
        ),
    };


    setFormLoading(true);

    try {

      /* ======================================================
         MODIFICATION
         ====================================================== */

      if (editing) {

        await api.put(
          `${endpoints.projects}${editing.id}/`,
          payload,
        );

        handleClose();

        onSuccess(
          "Le projet a été modifié avec succès.",
        );

        return;
      }


      /* ======================================================
         CREATION
         ====================================================== */

      await api.post(
        endpoints.projects,
        payload,
      );

      handleClose();

      onSuccess(
        "Le projet a été créé avec succès.",
      );

    } catch (err) {

      onError(
        apiError(
          err,
          editing
            ? "Impossible de modifier le projet."
            : "Impossible de créer le projet.",
        ),
      );

    } finally {
      setFormLoading(false);
    }
  }


  /* ==========================================================
     RENDER
     ========================================================== */

  if (!open) {
    return null;
  }


  return (
    <div
      className="projects-modal-overlay"
      onMouseDown={(
        event,
      ) => {

        if (
          event.target ===
          event.currentTarget
        ) {
          handleClose();
        }
      }}
    >

      <form
        className="projects-modal"
        onSubmit={submit}
      >

        {/* ==================================================
            HEADER
            ================================================== */}

        <div className="projects-modal-header">

          <div>

            <h2>
              {editing
                ? "Modifier le projet"
                : "Nouveau projet"}
            </h2>

            <p>
              {editing
                ? "Modifier les informations du tournage."
                : "Créer un nouveau tournage."}
            </p>

          </div>


          <button
            type="button"
            className="icon-btn"
            onClick={handleClose}
            disabled={formLoading}
            title="Fermer"
            aria-label="Fermer"
          >
            <X size={20} />
          </button>

        </div>


        {/* ==================================================
            FORM
            ================================================== */}

        <div className="projects-form">

          {/* =================================================
              NOM
              ================================================= */}

          <div
            className={`projects-form-group ${
              fieldErrors.nom
                ? "has-field-error"
                : ""
            }`}
          >

            <label>
              Nom du projet
            </label>

            <input
              type="text"
              value={form.nom}
              disabled={formLoading}
              onChange={(
                event,
              ) =>
                updateField(
                  "nom",
                  event.target.value,
                )
              }
              placeholder="Ex. Tournage documentaire"
            />

            {fieldErrors.nom && (
              <small className="projects-field-error">
                {fieldErrors.nom}
              </small>
            )}

          </div>


          {/* =================================================
              LIEU
              ================================================= */}

          <div className="projects-form-group">

            <label>
              Lieu
            </label>

            <input
              type="text"
              value={form.lieu}
              disabled={formLoading}
              onChange={(
                event,
              ) =>
                updateField(
                  "lieu",
                  event.target.value,
                )
              }
              placeholder="Ex. Fianarantsoa"
            />

          </div>


          {/* =================================================
              DATES
              ================================================= */}

          <div className="projects-date-grid">

            {/* ===============================================
                DATE DEBUT
                =============================================== */}

            <div
              className={`projects-form-group ${
                fieldErrors.date_debut
                  ? "has-field-error"
                  : ""
              }`}
            >

              <label>
                Date de début
              </label>

              <input
                type="date"
                value={
                  form.date_debut
                }
                disabled={formLoading}
                onChange={(
                  event,
                ) =>
                  updateField(
                    "date_debut",
                    event.target.value,
                  )
                }
              />

              {fieldErrors.date_debut && (
                <small className="projects-field-error">
                  {
                    fieldErrors.date_debut
                  }
                </small>
              )}

            </div>


            {/* ===============================================
                DATE FIN
                =============================================== */}

            <div
              className={`projects-form-group ${
                fieldErrors.date_fin
                  ? "has-field-error"
                  : ""
              }`}
            >

              <label>
                Date de fin
              </label>

              <input
                type="date"
                value={
                  form.date_fin
                }
                min={
                  form.date_debut ||
                  undefined
                }
                disabled={formLoading}
                onChange={(
                  event,
                ) =>
                  updateField(
                    "date_fin",
                    event.target.value,
                  )
                }
              />

              {fieldErrors.date_fin && (
                <small className="projects-field-error">
                  {
                    fieldErrors.date_fin
                  }
                </small>
              )}

            </div>

          </div>

        </div>


        {/* ==================================================
            FOOTER
            ================================================== */}

        <div className="projects-modal-footer">

          <Button
            type="button"
            variant="secondary"
            disabled={formLoading}
            onClick={handleClose}
          >
            Annuler
          </Button>


          <Button
            type="submit"
            disabled={formLoading}
          >
            {formLoading
              ? "Enregistrement..."
              : editing
                ? "Enregistrer"
                : "Créer"}
          </Button>

        </div>

      </form>

    </div>
  );
}