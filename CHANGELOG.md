# Changelog

Mudanças visíveis do MistakeMap, por versão.

O formato segue o [Keep a Changelog](https://keepachangelog.com/pt-BR/1.0.0/); a partir desta versão o projeto segue [Semantic Versioning](https://semver.org/lang/pt-BR/) (regras em [`CONTRIBUTING.md`, seção 28](.github/CONTRIBUTING.md#28-commits)). Para o histórico anterior a esta convenção, veja [Histórico recente](.github/README.md#historico) no README.

## [Não lançado]

### Adicionado

- Redes de escolas: unidades de uma mesma rede (ex.: Rede Nexo) ficam agrupadas no banco.

### Corrigido

- O banco passa a recusar financeiro e aluno na mesma conta, e papel de gestão (dono, coordenação, TI, financeiro) repetido em escola fora da mesma rede; antes só a tela escondia a troca (#160).

## [1.1.0] - 2026-12-01

### Adicionado

- Resposta a falha do modelo de IA: troca imediata para o próximo modelo e, por último, reserva automática no OpenRouter (independente do plano da escola) (#151).
- Vinheta animada na abertura do app (#155).
- Acordeão reutilizável (`ExpandablePanel`) no design system, a partir de tendências de UI de 2026 (#156).

### Corrigido

- Prazo do corte de preço do Claude, vencido, e scripts de verificação do banco no Windows (#152).
- Primeiro login de conta criada por convite/planilha (financeiro, TI etc.) num aparelho novo abria no modo estudante em vez do papel real (#158).
- Login com Google, que estava desligado em todas as plataformas por um bug só da Web; volta a funcionar no Android (#161).

### Removido

- Atalho "Já tenho conta: entrar" em "Quem é você?", resquício do padrão antigo de escolher o tipo de perfil antes de entrar (#159).
- Troca de perfil pelo botão de conta fora do app da Equipe: cada conta (aluno, professor, financeiro...) abre só no seu próprio perfil, sem alternar para outro nem para o de outra unidade (#160).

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
