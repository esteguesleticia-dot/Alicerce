import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

export default defineConfig({
  plugins: [react()],
  // Permite que o frontend leia exatamente os nomes cadastrados no Vercel.
  envPrefix: ['VITE_', 'SUPABASE_'],
});
