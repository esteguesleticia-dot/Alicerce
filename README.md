# Alicerce 🧱
**Sua obra, seus gastos, tudo no lugar.**

Aplicativo web responsivo para registrar despesas de construção/reforma, acompanhar pagamentos por participante e consolidar os custos da obra.

## Tecnologias
- React + Vite
- Supabase Auth, PostgreSQL, Storage e Realtime
- Recharts, XLSX e jsPDF

## Executar
1. Instale Node.js 20+.
2. Execute `npm install`.
3. Copie `.env.example` para `.env` e preencha a URL e a chave anon/public do seu projeto Supabase.
4. No SQL Editor do Supabase, execute `supabase/schema.sql`.
5. Em Authentication > URL Configuration, cadastre a URL do app como Site URL e Redirect URL.
6. Execute `npm run dev`.

## Configuração de compartilhamento
O administrador cria a obra e convida participantes em **Participantes**. O convite gera um link de cadastro com o código da obra. O participante cria sua própria conta e passa a ver os lançamentos compartilhados. Configure o Supabase Auth para permitir cadastro por e-mail.

## Segurança
O SQL configura Row Level Security e restringe os dados aos membros da mesma obra. Não publique a service-role key no frontend; use somente a chave anon/public.

## Funcionalidades
- Login/cadastro e recuperação de sessão pelo Supabase Auth.
- Obras compartilhadas, participantes e papéis de administrador/participante.
- Despesas com categoria, observações, método, responsável e comprovante.
- Painel individual e consolidado, filtros e pesquisa.
- Categorias personalizáveis, adiantamentos e reembolsos.
- Exportação XLSX/PDF e sincronização em tempo real.
- Rascunho local temporário para recuperar formulário em caso de queda de conexão.
