# Changelog

Mudanças visíveis do MistakeMap, por versão.

O formato segue o [Keep a Changelog](https://keepachangelog.com/pt-BR/1.0.0/); a partir desta versão o projeto segue [Semantic Versioning](https://semver.org/lang/pt-BR/) (regras em [`CONTRIBUTING.md`, seção 28](.github/CONTRIBUTING.md#28-commits)). Para o histórico anterior a esta convenção, veja [Histórico recente](.github/README.md#historico) no README.

## [Não lançado]

### Alterado

- Acordeão reutilizável (`ExpandablePanel`) no design system, a partir de tendências de UI de 2026 (#156).

### Desempenho

- Consultas independentes do dashboard do Início rodam em paralelo em vez de uma após a outra; políticas de RLS deixaram de reavaliar `auth.uid()`/`is_admin()` linha a linha; índices novos nas chaves estrangeiras do Mapa, Caderno de Erros, Estudar e Praticar; taxonomia de erros cacheada em memória, usada a cada análise de IA e a cada decisão do estudante (#157).

## [1.0.2] - 2026-11-30

### Adicionado

- Testes de banco (PostgreSQL/PGlite) na CI, antes só rodavam à mão (#139, #140).
- Mecanismo de aceite de Termos de Uso/Privacidade por versão, LGPD (#143).

### Corrigido

- Resposta numérica do servidor aceitava só uma unidade; agora aceita variações como "1020 kΩ" (QA-01, #136).
- Paginação do caderno de erros perdia uma nota quando duas tinham o mesmo horário de sincronização (QA-02, #137).
- Escape de CSV e formatação de milhar duplicados, que quebravam a planilha com `;`, aspas ou quebra de linha (#142).
- Teste de prazo da fatura sensível ao fuso horário do servidor (#145).
- Sete erros vistos em gravação de demonstração: sugestões, quiz, grafo do Mapa, tema claro/escuro, plural e etapa de estudo (#148).

### Alterado

- Tipografia padronizada e paletas de cor divergentes harmonizadas pelo tema (#141).
- Painéis administrativos com carregamento, erro e lista vazia padronizados (#144).
- Legibilidade e acessibilidade da cobrança (#146) e da entrada/cadastro (#147).
