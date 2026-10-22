import 'package:flutter/material.dart';

/// Campo de búsqueda en tiempo real para los listados.
///
/// Avisa en cada pulsación con [onChanged], de modo que el filtrado es
/// instantáneo sobre los datos ya cargados.
class Buscador extends StatefulWidget {
  const Buscador({
    super.key,
    required this.onChanged,
    this.hint = 'Buscar...',
    this.autofocus = false,
  });

  /// Se llama con el texto escrito (vacío al limpiar).
  final ValueChanged<String> onChanged;

  /// Texto de ayuda que se ve cuando el campo está vacío.
  final String hint;

  /// Si el campo recibe el foco al aparecer.
  final bool autofocus;

  @override
  State<Buscador> createState() => _BuscadorState();
}

class _BuscadorState extends State<Buscador> {
  final TextEditingController _controlador = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controlador.addListener(_alCambiarTexto);
  }

  @override
  void dispose() {
    _controlador
      ..removeListener(_alCambiarTexto)
      ..dispose();
    super.dispose();
  }

  void _alCambiarTexto() {
    if (mounted) setState(() {});
  }

  void _limpiar() {
    _controlador.clear();
    widget.onChanged('');
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: TextField(
        controller: _controlador,
        autofocus: widget.autofocus,
        onChanged: widget.onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: widget.hint,
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: _controlador.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Limpiar búsqueda',
                  onPressed: _limpiar,
                ),
          isDense: true,
          filled: true,
          fillColor: esquema.surfaceContainerHighest,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}
