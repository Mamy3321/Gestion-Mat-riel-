import type { ReactNode } from "react";
import {
  LoaderCircle,
  Search,
  Plus,
  Trash2,
  Pencil,
} from "lucide-react";

export function PageHeader({
  title,
  subtitle,
  action,
}: {
  title: string;
  subtitle?: string;
  action?: ReactNode;
}) {
  return (
    <div className="page-header">
      <div>
        <h1>{title}</h1>

        {subtitle && (
          <p>{subtitle}</p>
        )}
      </div>

      {action}
    </div>
  );
}

export function Button({
  children,
  variant = "primary",
  ...props
}: React.ButtonHTMLAttributes<HTMLButtonElement> & {
  variant?: "primary" | "secondary" | "danger";
}) {
  return (
    <button
      className={`btn btn-${variant}`}
      {...props}
    >
      {children}
    </button>
  );
}

export function SearchBox({
  value,
  onChange,
  placeholder = "Rechercher...",
}: {
  value: string;
  onChange: (v: string) => void;
  placeholder?: string;
}) {
  return (
    <div className="search-box">
      <Search size={18} />

      <input
        value={value}
        onChange={(e) =>
          onChange(e.target.value)
        }
        placeholder={placeholder}
      />
    </div>
  );
}

export function Loading() {
  return (
    <div className="loading">
      <LoaderCircle
        className="spin"
        size={28}
      />

      Chargement...
    </div>
  );
}

export function Empty({
  text = "Aucune donnée disponible.",
}) {
  return (
    <div className="empty">
      {text}
    </div>
  );
}

export function ConfirmDelete({
  onClick,
}: {
  onClick: () => void;
}) {
  return (
    <button
      className="table-action delete"
      title="Supprimer"
      onClick={onClick}
    >
      <Trash2 size={17} />
    </button>
  );
}

export function EditButton({
  onClick,
}: {
  onClick: () => void;
}) {
  return (
    <button
      className="table-action"
      title="Modifier"
      onClick={onClick}
    >
      <Pencil size={17} />
    </button>
  );
}

export { Plus };