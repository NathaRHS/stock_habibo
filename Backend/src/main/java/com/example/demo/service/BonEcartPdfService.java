package com.example.demo.service;

import java.io.ByteArrayOutputStream;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.List;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import com.example.demo.entity.DetailJournal;
import com.example.demo.entity.HistoriqueJournalMouvementStatut;
import com.example.demo.entity.JournalMouvement;
import com.example.demo.repository.HistoriqueJournalMouvementStatutRepository;
import com.example.demo.repository.JournalMouvementRepository;
import com.openhtmltopdf.pdfboxout.PdfRendererBuilder;

/**
 * Bon d'ecart en PDF d'une entree : les lots ou la quantite recue differe de
 * celle prevue sur le bon fournisseur, signales au controle (« Modifier »).
 *
 * Comme le bon de commande, il est calcule a la demande et n'est pas stocke.
 */
@Service
public class BonEcartPdfService {

    private static final DateTimeFormatter FORMAT_DATE = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm");
    private static final DateTimeFormatter FORMAT_JOUR = DateTimeFormatter.ofPattern("dd/MM/yyyy");

    private final JournalMouvementRepository journalRepository;
    private final HistoriqueJournalMouvementStatutRepository historiqueRepository;

    public BonEcartPdfService(
            JournalMouvementRepository journalRepository,
            HistoriqueJournalMouvementStatutRepository historiqueRepository) {
        this.journalRepository = journalRepository;
        this.historiqueRepository = historiqueRepository;
    }

    @Transactional(readOnly = true)
    public byte[] genererPdf(Long journalId) {
        JournalMouvement journal = journalRepository.findById(journalId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Journal introuvable"));

        if (!"ENTREE".equalsIgnoreCase(journal.getTypeMouvementJournal().getNomTypeMouvement())) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                    "Le bon d'écart concerne uniquement une entrée");
        }

        List<DetailJournal> lotsEnEcart = journal.getDetails().stream()
                .filter(DetailJournal::aUnEcart)
                .toList();
        if (lotsEnEcart.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND,
                    "Aucun écart n'a été signalé sur ce journal");
        }

        String html = construireHtml(journal, lotsEnEcart, dernierSignalement(journalId));

        try (ByteArrayOutputStream flux = new ByteArrayOutputStream()) {
            PdfRendererBuilder builder = new PdfRendererBuilder();
            builder.useFastMode();
            builder.withHtmlContent(html, null);
            builder.toStream(flux);
            builder.run();
            return flux.toByteArray();
        } catch (Exception exception) {
            throw new ResponseStatusException(
                    HttpStatus.INTERNAL_SERVER_ERROR,
                    "Impossible de générer le bon d'écart PDF",
                    exception);
        }
    }

    // Le dernier passage a MODIFIE dans l'historique : qui a signale l'ecart, et quand.
    private HistoriqueJournalMouvementStatut dernierSignalement(Long journalId) {
        List<HistoriqueJournalMouvementStatut> historique = historiqueRepository
                .findByJournalMouvementIdOrderByDateChangementAsc(journalId);
        HistoriqueJournalMouvementStatut dernier = null;
        for (HistoriqueJournalMouvementStatut ligne : historique) {
            if ("MODIFIE".equals(ligne.getStatut().getNom())) {
                dernier = ligne;
            }
        }
        return dernier;
    }

    private String construireHtml(
            JournalMouvement journal,
            List<DetailJournal> lotsEnEcart,
            HistoriqueJournalMouvementStatut signalement) {

        String signalePar = signalement == null || signalement.getUser() == null
                ? null
                : signalement.getUser().getUsername();
        String dateSignalement = signalement == null ? null : FORMAT_DATE.format(signalement.getDateChangement());

        StringBuilder html = new StringBuilder();
        html.append("""
                <!DOCTYPE html><html lang='fr'><head><meta charset='UTF-8' /><style>
                @page { size:A4; margin:18mm 14mm 19mm 14mm; @bottom-center { content:"Page " counter(page) " / " counter(pages); color:#71808a; font-size:8pt; } }
                *{box-sizing:border-box} body{font-family:Helvetica,Arial,sans-serif;color:#18212a;font-size:10pt}
                .header{border-bottom:2px solid #01498e;padding-bottom:14px;margin-bottom:18px}
                .brand{color:#01498e;font-size:11pt;font-weight:bold;letter-spacing:1px}
                h1{margin:8px 0 4px;font-size:22pt;font-weight:500}
                .subtitle{color:#667482;margin:0}
                .meta{width:100%;border-collapse:collapse;margin-bottom:18px}
                .meta td{width:25%;padding:10px;border:1px solid #dfe4e8;vertical-align:top}
                .label{display:block;color:#71808a;font-size:8pt;font-weight:bold;text-transform:uppercase}
                .meta strong{display:block;margin-top:5px;font-size:10pt}
                table.lignes{width:100%;border-collapse:collapse}
                .lignes th{padding:8px;background:#01498e;color:#fff;font-size:8pt;text-align:left;text-transform:uppercase}
                .lignes td{padding:9px 8px;border-bottom:1px solid #dfe4e8;vertical-align:top}
                .lignes tr:nth-child(even){background:#f7f9fa}
                .right{text-align:right}
                .ecart{font-size:12pt;font-weight:bold}
                .note{margin-top:18px;color:#667482;font-size:9pt}
                .signatures{width:100%;margin-top:40px;border-collapse:collapse}
                .signatures td{width:50%;padding-top:40px;border-top:1px solid #18212a;font-size:9pt;color:#667482}
                </style></head><body>""");

        html.append("<div class='header'><div class='brand'>HABIBO WMS - GESTION D'ENTREPOT</div>")
                .append("<h1>Bon d'écart</h1><p class='subtitle'>")
                .append("Lots dont la quantité reçue diffère du bon fournisseur.")
                .append("</p></div>");

        html.append("<table class='meta'><tr>")
                .append(cellule("Référence", journal.getReference()))
                .append(cellule("Fournisseur",
                        journal.getFournisseur() == null ? null : journal.getFournisseur().getNomSociete()))
                .append(cellule("Signalé par", signalePar))
                .append(cellule("Date du signalement", dateSignalement))
                .append("</tr></table>");

        html.append("<table class='lignes'><thead><tr>")
                .append("<th>Produit</th><th>DLC</th><th class='right'>Attendu</th>")
                .append("<th class='right'>Reçu</th><th class='right'>Écart</th>")
                .append("</tr></thead><tbody>");

        for (DetailJournal lot : lotsEnEcart) {
            int recu = lot.getQuantiteConditionnement() == null ? 0 : lot.getQuantiteConditionnement();
            int attendu = lot.getQuantiteConditionnementAttendue();
            int ecart = recu - attendu;

            html.append("<tr><td><strong>").append(texteHtml(lot.getArticle().getNomArticle()))
                    .append("</strong></td><td>")
                    .append(lot.getDlc() == null ? "-" : FORMAT_JOUR.format(lot.getDlc()))
                    .append("</td><td class='right'>").append(attendu)
                    .append("</td><td class='right'>").append(recu)
                    .append("</td><td class='right ecart'>").append(ecart > 0 ? "+" + ecart : String.valueOf(ecart))
                    .append("</td></tr>");
        }

        html.append("</tbody></table>")
                .append("<p class='note'>Quantités en conditionnements. Écart = reçu − attendu : ")
                .append("négatif = manquant, positif = excédent. Édité le ")
                .append(FORMAT_DATE.format(LocalDateTime.now()))
                .append(".</p>")
                .append("<table class='signatures'><tr><td>Responsable entrepôt</td><td>Fournisseur</td></tr></table>")
                .append("</body></html>");
        return html.toString();
    }

    private String cellule(String libelle, String valeur) {
        return "<td><span class='label'>" + texteHtml(libelle) + "</span><strong>" + texteHtml(valeur)
                + "</strong></td>";
    }

    // Les valeurs viennent de la base : on echappe tout ce qui va dans le HTML.
    private String texteHtml(String valeur) {
        if (valeur == null) {
            return "-";
        }
        return valeur.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
                .replace("\"", "&quot;").replace("'", "&#39;");
    }
}
