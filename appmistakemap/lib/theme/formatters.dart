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

// Início de fórmula numa planilha, mesmo depois de espaços. É a mesma regra
// de `csvCell` em `supabase/functions/_shared/platform_contract.ts`.
final _csvFormula = RegExp(r'^\s*[=+\-@\t\r]');

// Caracteres que só cabem numa célula entre aspas: o separador, as aspas e
// qualquer quebra de linha (LF, CR sozinho ou CRLF).
final _csvNeedsQuotes = RegExp(r'[;"\r\n]');

/// Célula de CSV (separador ponto e vírgula, para abrir direto no Excel em
/// português). Texto que começa com `=`, `+`, `-`, `@`, tabulação ou retorno
/// de carro, mesmo depois de espaços, vira texto com apóstrofo, para um nome
/// vindo do cadastro não virar fórmula na planilha (proteção contra CSV
/// injection). Em seguida, texto com `;`, `"` ou quebra de linha embutida
/// (LF, CR ou CRLF) é colocado entre aspas, com aspas internas duplicadas.
String csvCell(String value) {
  final guarded = _csvFormula.hasMatch(value) ? "'$value" : value;
  return _csvNeedsQuotes.hasMatch(guarded)
      ? '"${guarded.replaceAll('"', '""')}"'
      : guarded;
}
