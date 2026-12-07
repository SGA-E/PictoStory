import 'package:material_ui/material_ui.dart';

/// Une couleur fixe par personnage, dans l'ordre où ils apparaissent.
const characterColors = <Color>[
  Color(0xFF1E88E5), // bleu
  Color(0xFF43A047), // vert
  Color(0xFF8E24AA), // violet
  Color(0xFFE53935), // rouge
  Color(0xFF00897B), // sarcelle
  Color(0xFF6D4C41), // brun
];

Color characterColor(int index) =>
    index < 0 ? Colors.grey : characterColors[index % characterColors.length];

/// Couleur des pronoms que l'enseignant doit vérifier.
const checkColor = Color(0xFFF57C00);

/// Couleur des pronoms qui désignent une chose.
const thingColor = Color(0xFF757575);
