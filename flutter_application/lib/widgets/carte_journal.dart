import 'package:flutter/material.dart';
import 'package:flutter_application/models/journal_mouvement.dart';
import 'package:flutter_application/theme/habibo.dart';
import 'package:flutter_application/widgets/pastille_statut.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Les journaux, une petite carte blanche par journal.
/// [onOuvrir] reçoit le journal touché ; il n'est appelé que pour un journal
/// ouvrable, les autres sont légèrement atténués.
class GroupeJournaux extends StatelessWidget {
  const GroupeJournaux({
    super.key,
    required this.journaux,
    required this.onOuvrir,
  });

  final List<JournalMouvement> journaux;
  final ValueChanged<JournalMouvement> onOuvrir;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < journaux.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          LigneJournal(
            journal: journaux[i],
            onOuvrir: journaux[i].estOuvrable || journaux[i].estARanger
                ? () => onOuvrir(journaux[i])
                : null,
          ),
        ],
      ],
    );
  }
}

/// Une carte de journal : référence et nombre de produits en haut, icône du
/// type et statut en bas.
class LigneJournal extends StatelessWidget {
  const LigneJournal({super.key, required this.journal, this.onOuvrir});

  final JournalMouvement journal;
  final VoidCallback? onOuvrir;

  @override
  Widget build(BuildContext context) {
    final (libelleType, icone, couleurIcone) = _type(journal.type);
    final produits = journal.nombreProduits;

    // Un journal non ouvrable reste lisible : il ne réagit simplement pas au toucher.
    return Opacity(
      opacity: onOuvrir == null ? 0.85 : 1,
      child: Material(
        color: Habibo.surface,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOuvrir,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        journal.reference,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Habibo.texte,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '$produits produit${produits > 1 ? 's' : ''}',
                      style: const TextStyle(
                        color: Habibo.texte,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      icone,
                      size: 18,
                      color: couleurIcone,
                      semanticLabel: libelleType,
                    ),
                    const Spacer(),
                    TexteStatut(statut: journal.statut),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static (String, IconData, Color) _type(String type) {
    switch (type) {
      case 'ENTREE':
        return ('Entrée', LucideIcons.arrowDownLeft, Habibo.vert);
      case 'SORTIE':
        return ('Sortie', LucideIcons.arrowUpRight, Habibo.rouge);
      case 'INVENTAIRE':
        return ('Inventaire', LucideIcons.clipboardList, Habibo.bleu);
      default:
        return (type, LucideIcons.fileText, Habibo.texteSecondaire);
    }
  }
}
