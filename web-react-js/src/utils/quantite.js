// Les quantites sont stockees en pieces ; on les affiche en colis (carton, sac...).
const accorder = (nombre, nom) =>
  `${nombre} ${nom}${nombre > 1 && !/[sx]$/.test(nom) ? "s" : ""}`;

// enColis(26, { piecesParConditionnement: 12, nomConditionnement: "Carton" })
// -> "2 cartons + 2 pièces"
export function enColis(pieces, ligne) {
  if (pieces === null || pieces === undefined) return "—";
  const total = Math.abs(pieces);
  const signe = pieces < 0 ? "-" : "";
  const parColis = ligne?.piecesParConditionnement;
  if (!parColis) return signe + accorder(total, "pièce");

  const colis = Math.floor(total / parColis);
  const reste = total % parColis;
  const nom = ligne.nomConditionnement?.toLowerCase() ?? "colis";
  if (reste === 0) return signe + accorder(colis, nom);
  if (colis === 0) return signe + accorder(reste, "pièce");
  return `${signe}${accorder(colis, nom)} + ${accorder(reste, "pièce")}`;
}
