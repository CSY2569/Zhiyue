import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared by the library Scaffold and the shell's compact window-bar menu.
final libraryScaffoldKeyProvider = Provider<GlobalKey<ScaffoldState>>(
  (ref) => GlobalKey<ScaffoldState>(debugLabel: 'library-scaffold'),
);
