import { useState } from "react";

export const PAR_PAGE = 10;

// Découpe une liste en pages. Dès que `cle` change (recherche, filtre, tri),
// on revient à la première page.
export function usePagination(elements, cle = "") {
  const [etat, setEtat] = useState({ cle, page: 1 });
  if (etat.cle !== cle) setEtat({ cle, page: 1 });

  const total = elements.length;
  const totalPages = Math.max(1, Math.ceil(total / PAR_PAGE));
  const page = Math.min(etat.cle === cle ? etat.page : 1, totalPages);
  const debut = (page - 1) * PAR_PAGE;

  return {
    visibles: elements.slice(debut, debut + PAR_PAGE),
    pagination: { page, total, totalPages, onPage: (numero) => setEtat({ cle, page: numero }) },
  };
}
