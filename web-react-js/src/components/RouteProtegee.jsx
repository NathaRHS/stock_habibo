import { Navigate, Outlet } from "react-router-dom";
import { getAuthenticatedUser } from "../services/authService";

// Garde de route : confort d'interface uniquement. La vraie sécurité reste
// côté serveur (SecurityConfig) : même si cette garde est contournée depuis
// le navigateur, Spring répond 403 aux données interdites.
function RouteProtegee({ roles }) {
  const utilisateur = getAuthenticatedUser();

  // Pas connecté : retour à la connexion.
  if (!utilisateur) {
    return <Navigate to="/login" replace />;
  }

  // Connecté mais rôle non autorisé : retour à sa page d'accueil.
  if (!roles.includes(utilisateur.role)) {
    const accueil = utilisateur.role === "AUDITEUR" ? "/inventaires" : "/accueil";
    return <Navigate to={accueil} replace />;
  }

  return <Outlet />;
}

export default RouteProtegee;
