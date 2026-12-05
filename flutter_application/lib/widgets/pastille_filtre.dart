import 'package:flutter/material.dart';
import 'package:flutter_application/theme/habibo.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Petite pastille de filtre : bleue pleine si [actif], blanche sinon.
/// Avec [menu], elle porte les deux petites flèches d'un menu déroulant.
class PastilleFiltre extends StatelessWidget {
  const PastilleFiltre({
    super.key,
    required this.libelle,
    required this.actif,
    this.onTap,
    this.menu = false,
    this.surligne = false,
  });

  final String libelle;
  final bool actif;
  final VoidCallback? onTap;
  final bool menu;

  /// Un filtre est appliqué : fin contour bleu pour le rappeler.
  final bool surligne;

  @override
  Widget build(BuildContext context) {
    final couleurTexte = actif ? Colors.white : Habibo.bleu;

    return Material(
      color: actif ? Habibo.bleu : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: surligne
            ? const BorderSide(color: Habibo.bleu)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: menu ? 10 : 18,
            vertical: 8,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                libelle,
                style: TextStyle(
                  color: couleurTexte,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (menu) ...[
                const SizedBox(width: 6),
                const Icon(
                  LucideIcons.chevronsUpDown,
                  size: 14,
                  color: Habibo.texteSecondaire,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
