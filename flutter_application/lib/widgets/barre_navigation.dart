import 'package:flutter/material.dart';
import 'package:flutter_application/theme/habibo.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Les quatre entrées de la barre, dans l'ordre d'affichage.
enum OngletNavigation {
  scanner(LucideIcons.scanLine, 'Scanner'),
  validation(LucideIcons.squareCheckBig, 'Validation'),
  commandes(LucideIcons.store, 'Commandes'),
  journaux(LucideIcons.folder, 'Journaux');

  const OngletNavigation(this.icone, this.libelle);

  final IconData icone;
  final String libelle;
}

/// Barre de navigation flottante : pilule bleue Habibo avec quatre icônes blanches.
///
/// [actif] met l'icône de l'onglet courant en jaune ; `null` = aucun.
/// À placer en `bottomNavigationBar` d'un Scaffold.
///
/// Elle se replie d'un toucher sur la languette du dessus et se rouvre avec la
/// petite languette qui reste. Le choix est commun à tous les écrans.
class BarreNavigation extends StatelessWidget {
  const BarreNavigation({super.key, required this.onSelection, this.actif});

  /// Vrai quand l'utilisateur a replié la barre ; partagé par tous les écrans.
  static final ValueNotifier<bool> replie = ValueNotifier<bool>(false);

  final OngletNavigation? actif;
  final ValueChanged<OngletNavigation> onSelection;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: ValueListenableBuilder<bool>(
        valueListenable: replie,
        builder: (context, estReplie, _) => AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          alignment: Alignment.bottomCenter,
          child: estReplie ? _languette(ouvrir: true) : _barre(),
        ),
      ),
    );
  }

  /// Petite languette bleue : replie la barre (chevron bas) ou la rouvre (haut).
  Widget _languette({required bool ouvrir}) {
    return Semantics(
      button: true,
      label: ouvrir ? 'Afficher la barre de navigation' : 'Replier la barre',
      child: GestureDetector(
        onTap: () => replie.value = !ouvrir,
        behavior: HitTestBehavior.opaque,
        child: Container(
          alignment: Alignment.center,
          // Zone tactile large, languette discrète.
          width: ouvrir ? 120 : 64,
          height: ouvrir ? 44 : 22,
          padding: EdgeInsets.only(bottom: ouvrir ? 8 : 0),
          child: Container(
            width: 56,
            height: ouvrir ? 26 : 22,
            decoration: BoxDecoration(
              color: Habibo.bleu,
              borderRadius: ouvrir
                  ? BorderRadius.circular(13)
                  : const BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Icon(
              ouvrir ? LucideIcons.chevronUp : LucideIcons.chevronDown,
              size: 16,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  Widget _barre() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _languette(ouvrir: false),
        Padding(
          padding: const EdgeInsets.fromLTRB(Habibo.marge, 0, Habibo.marge, 16),
          child: Container(
            height: 66,
            decoration: BoxDecoration(
              color: Habibo.bleu,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Habibo.bleu.withValues(alpha: 0.25),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final onglet in OngletNavigation.values)
                  _Entree(
                    onglet: onglet,
                    actif: onglet == actif,
                    onTap: () => onSelection(onglet),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Entree extends StatelessWidget {
  const _Entree({
    required this.onglet,
    required this.actif,
    required this.onTap,
  });

  final OngletNavigation onglet;
  final bool actif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: actif,
      label: onglet.libelle,
      child: InkResponse(
        onTap: onTap,
        radius: 32,
        child: SizedBox(
          width: 52,
          height: 46,
          // L'onglet courant passe en jaune, les autres restent blancs.
          child: Icon(
            onglet.icone,
            size: 26,
            color: actif ? Habibo.jaune : Colors.white,
          ),
        ),
      ),
    );
  }
}
