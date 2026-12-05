import 'package:flutter/material.dart';
import 'package:flutter_application/screens/ecran_profil.dart';
import 'package:flutter_application/services/session_utilisateur.dart';
import 'package:flutter_application/theme/habibo.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Rond avec les initiales de la personne connectée. Au toucher, il ouvre son
/// profil : on peut donc le poser en haut à droite de n'importe quel écran.
/// Rien ne s'affiche tant que personne n'est connecté.
class BoutonProfil extends StatelessWidget {
  const BoutonProfil({
    super.key,
    this.taille = 44,
    this.surFondSombre = false,
    this.plein = false,
  });

  final double taille;

  /// Rond bleu plein, initiales blanches et petit point vert « en ligne ».
  final bool plein;

  /// À utiliser sur une barre foncée : le rond devient clair et transparent.
  final bool surFondSombre;

  void _ouvrir(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EcranProfil(
          baseUrl: SessionUtilisateur.baseUrl!,
          accessToken: SessionUtilisateur.accessToken!,
          userId: SessionUtilisateur.userId!,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!SessionUtilisateur.connecte) return const SizedBox.shrink();

    final initiales = SessionUtilisateur.initiales;
    final clair = surFondSombre || plein;
    final couleurTexte = clair ? Colors.white : Habibo.texte;
    final photo = SessionUtilisateur.photo;

    final Widget repli = initiales == null
        ? Icon(
            LucideIcons.user,
            size: taille * 0.45,
            color: clair ? Colors.white : Habibo.texteSecondaire,
          )
        : Text(
            initiales,
            style: TextStyle(
              color: couleurTexte,
              fontSize: taille * 0.32,
              fontWeight: FontWeight.w700,
            ),
          );

    final rond = Container(
      width: taille,
      height: taille,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: plein
            ? Habibo.bleu
            : surFondSombre
            ? Colors.white.withValues(alpha: 0.12)
            : Habibo.surface,
        shape: BoxShape.circle,
        border: plein
            ? null
            : Border.all(
                color: surFondSombre
                    ? Colors.white.withValues(alpha: 0.6)
                    : Habibo.bleu,
                width: 1.5,
              ),
      ),
      child: (photo == null || photo.isEmpty)
          ? repli
          : ClipOval(
              child: Image.network(
                '${SessionUtilisateur.baseUrl}/$photo',
                width: taille,
                height: taille,
                fit: BoxFit.cover,
                // Photo introuvable ou serveur injoignable : les initiales.
                errorBuilder: (contexte, erreur, pile) => repli,
              ),
            ),
    );

    return GestureDetector(
      onTap: () => _ouvrir(context),
      child: Semantics(
        button: true,
        label: 'Mon profil',
        child: plein
            ? Stack(
                clipBehavior: Clip.none,
                children: [
                  rond,
                  Positioned(
                    right: -1,
                    bottom: -1,
                    child: Container(
                      width: taille * 0.3,
                      height: taille * 0.3,
                      decoration: BoxDecoration(
                        color: Habibo.vert,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
                ],
              )
            : rond,
      ),
    );
  }
}
