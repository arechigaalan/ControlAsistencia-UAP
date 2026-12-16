import 'package:flutter/material.dart';

/// Confirmaciones destructivas con una jerarquía visual común.
Future<bool?> mostrarDialogoEliminacion(
  BuildContext context, {
  required String titulo,
  required String principal,
  String? secundario,
  String? detalle,
  String? aviso,
  bool escribirEliminar = true,
  bool irreversible = true,
  IconData icono = Icons.delete_outline,
}) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (ctx) => _DialogoEliminacion(
    titulo: titulo, principal: principal, secundario: secundario,
    detalle: detalle, aviso: aviso, escribirEliminar: escribirEliminar,
    irreversible: irreversible, icono: icono,
  ),
);

/// Confirmación no destructiva con el mismo diseño y acción principal dorada.
Future<bool?> mostrarDialogoConfirmacion(
  BuildContext context, {
  required String titulo,
  required String principal,
  String? secundario,
  String? detalle,
  String? aviso,
  String accion = 'Aceptar',
  IconData icono = Icons.check_circle_outline,
}) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _DialogoEliminacion(
    titulo: titulo, principal: principal, secundario: secundario,
    detalle: detalle, aviso: aviso, escribirEliminar: false,
    irreversible: false, icono: icono, destructivo: false, accion: accion,
  ),
);

class _DialogoEliminacion extends StatefulWidget {
  final String titulo, principal, accion;
  final String? secundario, detalle, aviso;
  final bool escribirEliminar, irreversible, destructivo;
  final IconData icono;
  const _DialogoEliminacion({required this.titulo, required this.principal,
    required this.aviso, required this.escribirEliminar, required this.irreversible,
    required this.icono, this.secundario, this.detalle,
    this.destructivo = true, this.accion = 'Eliminar'});

  @override
  State<_DialogoEliminacion> createState() => _DialogoEliminacionState();
}

class _DialogoEliminacionState extends State<_DialogoEliminacion> {
  bool confirmado = false;
  static const azul = Color(0xFF01152E);
  static const dorado = Color(0xFFE3C076);
  static const rojo = Color(0xFFB42318);

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    title: Column(children: [
      CircleAvatar(radius: 26,
        backgroundColor: widget.destructivo ? const Color(0xFFFEE4E2) : const Color(0xFFFFF8E8),
        child: Icon(widget.icono, color: widget.destructivo ? rojo : azul, size: 28)),
      const SizedBox(height: 10),
      Text(widget.titulo, textAlign: TextAlign.center,
        style: const TextStyle(color: azul, fontWeight: FontWeight.w800, fontSize: 21)),
    ]),
    content: SizedBox(width: 320, child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(width: double.infinity, padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: azul, borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          Text(widget.principal, textAlign: TextAlign.center,
            style: const TextStyle(color: dorado, fontSize: 20, fontWeight: FontWeight.w800)),
          if (widget.secundario != null) ...[
            const SizedBox(height: 5),
            Text(widget.secundario!, textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
          ],
          if (widget.detalle != null) ...[
            const SizedBox(height: 5),
            Text(widget.detalle!, textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFD1D9E3), fontSize: 13)),
          ],
        ])),
      if (widget.aviso != null && widget.aviso!.trim().isNotEmpty) ...[
        const SizedBox(height: 14),
        Text(widget.aviso!, textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFF5B6573), fontSize: 14)),
      ],
      if (widget.irreversible) ...[
        SizedBox(height: widget.aviso == null || widget.aviso!.trim().isEmpty ? 14 : 6),
        const Text('Esta acción es irreversible.', textAlign: TextAlign.center,
          style: TextStyle(color: rojo, fontSize: 13, fontWeight: FontWeight.w600)),
      ],
      if (widget.escribirEliminar) ...[
        const SizedBox(height: 16),
        TextField(textCapitalization: TextCapitalization.characters,
          autocorrect: false, textInputAction: TextInputAction.done,
          onChanged: (value) => setState(() => confirmado = value.trim().toUpperCase() == 'ELIMINAR'),
          onSubmitted: (_) => FocusScope.of(context).unfocus(),
          decoration: const InputDecoration(labelText: 'Escribe ELIMINAR', border: OutlineInputBorder())),
      ],
    ])),
    actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
    actions: [Row(children: [
      Expanded(child: FilledButton(onPressed: () => Navigator.pop(context, false),
        style: _estilo(azul), child: const Text('Cancelar', textAlign: TextAlign.center))),
      const SizedBox(width: 10),
      Expanded(child: FilledButton(
        onPressed: !widget.escribirEliminar || confirmado ? () => Navigator.pop(context, true) : null,
        style: _estilo(widget.destructivo ? rojo : dorado,
          foreground: widget.destructivo ? Colors.white : azul),
        child: Text(widget.accion, textAlign: TextAlign.center))),
    ])],
  );

  ButtonStyle _estilo(Color color, {Color foreground = Colors.white}) => FilledButton.styleFrom(
    backgroundColor: color, foregroundColor: foreground,
    minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 6),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
  );
}
