-- Medición de uso de Escuadrón Gaviota (proyecto Supabase "gaviota-salas", cuenta personal).
-- Pegar entero en SQL Editor y pulsar Run. Se puede repetir sin perder datos.
-- Guarda un número al azar por equipo: ni nombre, ni correo, ni IP. Se borra a los 180 días.
-- El juego solo puede llamar a medir(); nadie de fuera puede leer estos datos.
create schema if not exists medicion;
revoke all on schema medicion from public, anon, authenticated;

create table if not exists medicion.eventos (
	id bigint generated always as identity primary key,
	at timestamptz not null default now(),
	jugador uuid not null,
	partida uuid not null,
	evento text not null,
	valor int not null,
	nivel int not null,
	segundos int not null,
	caidas int not null,
	chasis text not null,
	equipo text not null,
	canal text not null,
	version text not null,
	en_linea boolean not null
);
create index if not exists eventos_jugador on medicion.eventos (jugador, at);
create index if not exists eventos_at on medicion.eventos (at);
alter table medicion.eventos enable row level security;

create or replace function public.medir(p_jugador uuid, p_partida uuid, p_evento text, p_valor int, p_nivel int,
	p_segundos int, p_caidas int, p_chasis text, p_equipo text, p_canal text, p_version text, p_en_linea boolean) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
	if p_jugador is null or p_partida is null
		or coalesce(p_evento, '') not in ('oleada', 'victoria', 'tutorial')
		or coalesce(p_equipo, '') not in ('celular', 'navegador', 'app')
		or coalesce(p_canal, '') not in ('beta', 'estable', 'app')
		or coalesce(p_valor, -1) not between 0 and 999 or coalesce(p_nivel, -1) not between 0 and 99
		or length(coalesce(p_chasis, '')) > 30 or length(coalesce(p_version, '')) > 40 then
		return false;
	end if;
	-- Topes: por equipo y en total, para que nadie pueda llenar la base gratuita.
	if (select count(*) from medicion.eventos where jugador = p_jugador and at > now() - interval '1 day') >= 400
		or (select count(*) from medicion.eventos where at > now() - interval '1 day') >= 20000 then
		return false;
	end if;
	insert into medicion.eventos (jugador, partida, evento, valor, nivel, segundos, caidas, chasis, equipo, canal, version, en_linea)
	values (p_jugador, p_partida, p_evento, p_valor, p_nivel, least(greatest(coalesce(p_segundos, 0), 0), 86400),
		least(greatest(coalesce(p_caidas, 0), 0), 999), coalesce(p_chasis, ''), p_equipo, p_canal, coalesce(p_version, ''), coalesce(p_en_linea, false));
	if random() < 0.01 then
		delete from medicion.eventos where at < now() - interval '180 days';
	end if;
	return true;
end $$;
revoke execute on function public.medir(uuid, uuid, text, int, int, int, int, text, text, text, text, boolean) from public;
grant execute on function public.medir(uuid, uuid, text, int, int, int, int, text, text, text, text, boolean) to anon, authenticated;

-- =====================================================================
-- Consultas para ti (SQL Editor):
--   select * from medicion.resumen;     jugadores, partidas, victorias y cuántos volvieron, por canal
--   select * from medicion.abandono;    nivel 1: cuántas partidas llegaron a cada oleada y cuántas quedaron ahí
--   select * from medicion.por_equipo;  celular, navegador y app
-- =====================================================================
create or replace view medicion.partidas as
select partida, min(jugador::text)::uuid as jugador, min(at) as inicio, max(nivel) as nivel, max(equipo) as equipo, max(canal) as canal,
	max(valor) filter (where evento = 'oleada') as oleada, bool_or(evento = 'victoria') as victoria, max(caidas) as caidas
from medicion.eventos group by partida;

create or replace view medicion.dias as
select distinct canal, jugador, (at at time zone 'America/Santiago')::date as dia from medicion.eventos;

-- "volvieron_dia_siguiente" solo mira a quienes ya tuvieron un día siguiente completo.
create or replace view medicion.resumen as
with primero as (select canal, jugador, min(dia) as dia from medicion.dias group by canal, jugador),
vuelta as (
	select p.canal, count(*) as jugadores,
		count(*) filter (where p.dia < (now() at time zone 'America/Santiago')::date - 1) as con_dia_siguiente,
		count(*) filter (where p.dia < (now() at time zone 'America/Santiago')::date - 1
			and exists (select 1 from medicion.dias d where d.canal = p.canal and d.jugador = p.jugador and d.dia = p.dia + 1)) as volvieron_dia_siguiente
	from primero p group by p.canal)
select v.*, (select count(*) from medicion.partidas x where x.canal = v.canal) as partidas,
	(select count(distinct x.jugador) from medicion.partidas x where x.canal = v.canal and x.victoria) as ganaron_nivel_1
from vuelta v order by v.canal;

create or replace view medicion.abandono as
select canal, n as oleada, count(*) filter (where oleada >= n) as llegaron,
	count(*) filter (where oleada = n and not victoria) as quedaron_ahi,
	count(*) filter (where victoria and n = 5) as ganaron
from medicion.partidas cross join generate_series(1, 5) n
where nivel = 1 group by canal, n order by canal, n;

create or replace view medicion.por_equipo as
select canal, equipo, count(distinct jugador) as jugadores, count(*) as partidas, round(avg(oleada), 1) as oleada_media,
	round(avg(caidas), 1) as caidas_media, count(*) filter (where victoria) as victorias
from medicion.partidas group by canal, equipo order by canal, equipo;
