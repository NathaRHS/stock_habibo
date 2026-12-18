import { useEffect, useState } from "react";
import { useLocation, useNavigate } from "react-router-dom";
import { ArrowDown, ArrowUp, ChevronsUpDown, Search } from "lucide-react";
import LienUser from "../components/LienUser";
import Sidebar from "../components/Sidebar";
import { getAccessToken } from "../services/authService";
import "./css/CreateUtilisateur.css";
// Même feuille de style que les listes d'articles et de journaux.
import styles from "../new-pages/ListeJournal/ListeJournal.module.css";
import Pagination from "../components/Pagination";
import { usePagination } from "../components/usePagination";

function ListeUtilisateur() {
  const navigate = useNavigate();
  const springUrl = import.meta.env.VITE_SPRING_URL;
  const location = useLocation();
  const [utilisateurs, setUtilisateurs] = useState([]);
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(true);
  const [role, setRole] = useState("TOUS");
  const [recherche, setRecherche] = useState("");
  // cle = colonne triée (null = aucune), sens = 1 croissant, -1 décroissant.
  const [tri, setTri] = useState({ cle: null, sens: 1 });

  useEffect(() => {
    const controller = new AbortController();

    async function chargerUtilisateurs() {
      const token = getAccessToken();
      if (!token) {
        setError("Connectez-vous pour consulter les utilisateurs.");
        setLoading(false);
        return;
      }
      try {
        const response = await fetch(`${springUrl}/user`, {
          headers: { Accept: "application/json", Authorization: `Bearer ${token}` },
          signal: controller.signal,
        });
        if (!response.ok) {
          throw new Error(`Impossible de récupérer les utilisateurs (${response.status}).`);
        }
        const data = await response.json();
        setUtilisateurs(Array.isArray(data) ? data : []);
      } catch (requestError) {
        if (requestError.name !== "AbortError") {
          setError(requestError.message || "Impossible de joindre le serveur.");
        }
      } finally {
        if (!controller.signal.aborted) setLoading(false);
      }
    }

    chargerUtilisateurs();
    return () => controller.abort();
  }, [springUrl]);

  // La liste des rôles présents, sans doublon.
  const roles = [...new Set(utilisateurs.map((u) => u.role).filter(Boolean))];

  // 1. Filtrer par rôle et par texte.
  const texte = recherche.trim().toLowerCase();
  const resultats = utilisateurs.filter((u) => {
    if (role !== "TOUS" && u.role !== role) return false;
    const contenu = `${u.username} ${u.matricule} ${u.email} ${u.role}`;
    return contenu.toLowerCase().includes(texte);
  });

  // 2. Trier (resultats est déjà une copie, on peut la trier directement).
  if (tri.cle) {
    resultats.sort((a, b) => {
      const va = String(a[tri.cle] ?? "");
      const vb = String(b[tri.cle] ?? "");
      return va.localeCompare(vb, "fr") * tri.sens;
    });
  }

  // 1er clic : croissant, 2e : décroissant, 3e : plus de tri.
  const trier = (cle) => {
    if (tri.cle !== cle) setTri({ cle, sens: 1 });
    else if (tri.sens === 1) setTri({ cle, sens: -1 });
    else setTri({ cle: null, sens: 1 });
  };

  const { visibles, pagination } = usePagination(resultats, `${role}|${recherche}|${tri.cle}|${tri.sens}`);

  return (
    <div className={styles.shell}>
      <Sidebar />
      <main className={styles.page}>
        <header className={styles.heading}>
          <h1>Utilisateurs</h1>
          <button
            className={`${styles.primary} bouton-lien`}
            onClick={() => navigate("/users/create")}
            style={{ display: "inline-flex", alignItems: "center" }}
            type="button"
          >
            Créer un compte
          </button>
        </header>

        {location.state?.success && (
          <p className="users-success" role="status">
            {location.state.success}
          </p>
        )}

        <div className={styles.toolbar}>
          <div className={styles.filters}>
            <div className={styles.segmented} role="group" aria-label="Rôle">
              <button
                className={role === "TOUS" ? styles.segmentActive : undefined}
                onClick={() => setRole("TOUS")}
                type="button"
              >
                Tous <span>{utilisateurs.length}</span>
              </button>
              {roles.map((nom) => (
                <button
                  className={role === nom ? styles.segmentActive : undefined}
                  key={nom}
                  onClick={() => setRole(nom)}
                  type="button"
                >
                  {nom} <span>{utilisateurs.filter((u) => u.role === nom).length}</span>
                </button>
              ))}
            </div>
          </div>

          <label className={styles.search}>
            <Search size={18} aria-hidden="true" />
            <input
              aria-label="Rechercher un utilisateur"
              onChange={(event) => setRecherche(event.target.value)}
              placeholder="Rechercher"
              type="search"
              value={recherche}
            />
          </label>
        </div>

        {error && (
          <p className={styles.error} role="alert">
            {error}
          </p>
        )}

        <div className={styles.tableScroll}>
          <table className={styles.table}>
            <thead>
              <tr>
                <EnTeteTriable cle="username" tri={tri} onTri={trier}>
                  Utilisateur
                </EnTeteTriable>
                <EnTeteTriable cle="matricule" tri={tri} onTri={trier}>
                  Matricule
                </EnTeteTriable>
                <EnTeteTriable cle="email" tri={tri} onTri={trier}>
                  Email
                </EnTeteTriable>
                <EnTeteTriable cle="role" tri={tri} onTri={trier}>
                  Rôle
                </EnTeteTriable>
              </tr>
            </thead>
            <tbody>
              {loading ? (
                <tr>
                  <td className={styles.empty} colSpan={4}>
                    Chargement des utilisateurs…
                  </td>
                </tr>
              ) : resultats.length === 0 ? (
                <tr>
                  <td className={styles.empty} colSpan={4}>
                    Aucun utilisateur ne correspond à ces filtres.
                  </td>
                </tr>
              ) : (
                visibles.map((utilisateur) => (
                  <tr key={utilisateur.id}>
                    <td>
                      <LienUser
                        avecPhoto
                        nom={utilisateur.username}
                        photoUrl={utilisateur.imageUser}
                        userId={utilisateur.id}
                      />
                    </td>
                    <td>{utilisateur.matricule}</td>
                    <td>{utilisateur.email || "—"}</td>
                    <td>
                      <span className={`${styles.badge} ${styles.neutral}`}>{utilisateur.role}</span>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
        <Pagination {...pagination} />
      </main>
    </div>
  );
}

function EnTeteTriable({ cle, tri, onTri, children }) {
  const actif = tri.cle === cle;
  const Icone = !actif ? ChevronsUpDown : tri.sens === 1 ? ArrowUp : ArrowDown;
  return (
    <th aria-sort={!actif ? "none" : tri.sens === 1 ? "ascending" : "descending"}>
      <button className={styles.sortButton} onClick={() => onTri(cle)} type="button">
        {children}
        <Icone size={14} aria-hidden="true" />
      </button>
    </th>
  );
}

export default ListeUtilisateur;
