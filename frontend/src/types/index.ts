export type Role =
  | "admin"
  | "equipe"
  | "utilisateur"
  | string;

export interface User {
  id: number;

  username?: string;

  first_name?: string;
  last_name?: string;

  nom?: string;
  prenom?: string;

  email: string;

  role: Role;

  validation_status?:
    | "pending"
    | "approved"
    | "rejected"
    | string;

  actif?: boolean;
  is_active?: boolean;

  photo?: string | null;
}

export interface Categorie {
  id: number;
  nom: string;
}

export interface MaterielAccessoire {
  id: number;
  nom: string;
  categorie?: string;
  marque?: string;
  modele?: string;
  numero_serie?: string;
  etat?: string;
}

export interface Materiel {
  id: number;
  nom: string;
  marque?: string;
  modele?: string;
  numero_serie?: string;
  qr_code?: string;
  etat?: string;
  statut?: string;
  categorie?: number | Categorie | null;
  categorie_nom?: string;
  photo?: string | null;

  kit_parent?: number | null;
  kit_parent_nom?: string | null;

  accessoires?: MaterielAccessoire[];
}

export interface Projet {
  id: number;
  nom: string;
  date_debut: string;
  date_fin: string;
  lieu?: string;
  materiels?: Materiel[];
  equipe?: User[];
}

export interface Emprunt {
  id: number;

  materiel?: number | Materiel;
  materiel_nom?: string;
  materiel_qr?: string;

  utilisateur?: number | User;
  utilisateur_nom?: string;

  motif?: string;

  date_depart_prevue?: string;
  date_retour_prevue?: string;

  date_depart_reelle?: string | null;
  date_retour_reelle?: string | null;

  montant?: number | string | null;

  statut?:
    | "planifie"
    | "en_cours"
    | "en_retard"
    | "retourne"
    | "annule"
    | string;

  notes?: string;

  created_by?: number | User;
  created_by_nom?: string;

  created?: string;
}

export interface Notification {
  id: number;

  utilisateur?: number | null;
  utilisateur_nom?: string;

  titre: string;
  message: string;

  lu: boolean;

  created: string;
}

export interface Dashboard {
  total_materiels?: number;
  materiels_disponibles?: number;
  materiels_tournage?: number;
  materiels_maintenance?: number;
  materiels_hors_service?: number;

  total_projets?: number;

  total_emprunts?: number;

  notifications_non_lues?: number;

  [key: string]: unknown;
}