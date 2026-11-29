// Formatação de números e texto compartilhada entre telas e exportações.

/// Inteiro arredondado com separador de milhar: 12345 → "12.345".
String formatThousands(num value) {
  final rounded = value.round();
  final digits = rounded.abs().toString();
  final buffer = StringBuffer(rounded < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// Célula de CSV (separador ponto e vírgula, para abrir direto no Excel em
/// português). Texto que começa com `=`, `+`, `-`, `@` ou tabulação vira texto
/// com apóstrofo, para um nome vindo do cadastro não virar fórmula na
/// planilha (proteção contra CSV injection). Em seguida, texto com `;`, `"`
/// ou quebra de linha embutida é colocado entre aspas, com aspas internas
/// duplicadas.
String csvCell(String value) {
  final guarded = RegExp(r'^[=+\-@\t\r]').hasMatch(value) ? "'$value" : value;
  return guarded.contains(';') ||
          guarded.contains('"') ||
          guarded.contains('\n')
      ? '"${guarded.replaceAll('"', '""')}"'
      : guarded;
}
