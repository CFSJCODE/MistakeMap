# Regras extras do R8 para o build release (AGP 9 + R8 mais estrito).
#
# O WorkManager (vem com o google_mobile_ads) cria o banco interno dele por
# reflexão: Room instancia `WorkDatabase_Impl` pelo construtor sem argumentos.
# A regra de consumo do Room mantém a classe, mas no AGP 9 manter a classe não
# mantém mais o construtor. Sem ele o app fecha ao abrir, antes de qualquer
# tela ("Failed to create an instance of androidx.work.impl.WorkDatabase"),
# como aconteceu na 1.2.1+6.
-keep class * extends androidx.room.RoomDatabase {
    <init>();
}
