import { ChevronLeft, ChevronRight } from "lucide-react";
import { PAR_PAGE } from "./usePagination";
import styles from "./Pagination.module.css";

// Les numéros à afficher : le premier, le dernier et les voisins de la page courante.
function pagesAffichees(courante, total) {
  const numeros = new Set([1, total, courante - 1, courante, courante + 1]);
  const triees = [...numeros].filter((numero) => numero >= 1 && numero <= total).sort((a, b) => a - b);

  const resultat = [];
  triees.forEach((numero, index) => {
    if (index > 0 && numero - triees[index - 1] > 1) resultat.push("…");
    resultat.push(numero);
  });
  return resultat;
}

// Rien à afficher tant que tout tient sur une seule page.
function Pagination({ page, total, totalPages, onPage }) {
  if (totalPages <= 1) return null;

  return (
    <footer className={styles.pied}>
      <span>
        {(page - 1) * PAR_PAGE + 1}–{Math.min(page * PAR_PAGE, total)} sur {total}
      </span>

      <nav aria-label="Pagination" className={styles.pagination}>
        <button aria-label="Page précédente" disabled={page === 1} onClick={() => onPage(page - 1)} type="button">
          <ChevronLeft aria-hidden="true" size={16} />
        </button>
        {pagesAffichees(page, totalPages).map((numero, index) =>
          numero === "…" ? (
            <span className={styles.ellipse} key={`ellipse-${index}`}>
              …
            </span>
          ) : (
            <button
              aria-current={numero === page ? "page" : undefined}
              className={numero === page ? styles.pageActive : undefined}
              key={numero}
              onClick={() => onPage(numero)}
              type="button"
            >
              {numero}
            </button>
          ),
        )}
        <button aria-label="Page suivante" disabled={page === totalPages} onClick={() => onPage(page + 1)} type="button">
          <ChevronRight aria-hidden="true" size={16} />
        </button>
      </nav>
    </footer>
  );
}

export default Pagination;
