-- Religa o banner AdMob. O crash ao abrir da 1.2.1+6 era o R8 removendo o
-- construtor de WorkDatabase_Impl (WorkManager), corrigido na 1.2.2+7.
update public.ad_config
   set banner_enabled = true,
       updated_at = now()
 where id;
