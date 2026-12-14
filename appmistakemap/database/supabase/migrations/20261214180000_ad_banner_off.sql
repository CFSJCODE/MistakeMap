-- Desliga o banner AdMob de novo: a versão 1.2.1+6 (IDs reais) fecha ao
-- abrir no Android. Fica desligado até achar a causa do crash.
update public.ad_config
   set banner_enabled = false,
       updated_at = now()
 where id;
