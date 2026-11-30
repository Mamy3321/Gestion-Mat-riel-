# Gestion de Matériel — Web React

Frontend Web React + TypeScript pour l'application de gestion de matériel audiovisuel.

## Architecture

- React + TypeScript + Vite
- Django REST Framework comme API
- PostgreSQL comme base de données
- Flutter Android reste le client mobile

## Installation

```powershell
cd "D:\Gestion de materiel"
npm create vite@latest web -- --template react-ts
```

Puis remplacer le contenu de `web` par ce projet, et :

```powershell
cd web
npm install
npm run dev
```

## API

Par défaut :
`http://127.0.0.1:8000/api`

Pour changer l'URL :

```powershell
$env:VITE_API_URL="http://192.168.43.122:8000/api"
npm run dev
```

Ou créer `.env` :

```env
VITE_API_URL=http://127.0.0.1:8000/api
```

## Important

Les routes utilisées sont celles du backend actuel :
- `/auth/login/`
- `/dashboard/`
- `/materiels/`
- `/categories/`
- `/projets/`
- `/reservations/`
- `/emprunts/`
- `/maintenances/`
- `/notifications/`
- `/users/`

Si un nom de route diffère dans le backend, modifier uniquement `src/api/api.ts`.
