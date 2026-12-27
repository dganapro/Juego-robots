-- TOP mundial de Resistencia (Escuadrón Gaviota, proyecto Supabase "gaviota-salas", cuenta personal).
-- Pegar entero en SQL Editor y pulsar Run. Se puede repetir sin perder datos.
-- Guarda: apodo elegido por el jugador, robot, resultado y un número al azar por equipo. Ni correo ni IP.
-- El puntaje llega desde el equipo del jugador: aquí se rechaza lo imposible, no toda trampa.
--
-- Para moderar (SQL Editor):
--   select partida, apodo, oleada, puntos, fin from top.partidas where fin is not null order by puntos desc limit 50;
--   update top.partidas set oculta = true where partida = '...';          quitar una marca
--   insert into top.prohibidas values ('palabra');                        vetar un apodo que la contenga
create schema if not exists top;
revoke all on schema top from public, anon, authenticated;

create table if not exists top.partidas (
	partida uuid primary key default gen_random_uuid(),
	jugador uuid not null,
	version text not null,
	inicio timestamptz not null default now(),
	fin timestamptz,
	apodo text,
	chasis text,
	oleada int,
	puntos int,
	bajas int,
	segundos int,
	equipo text,
	oculta boolean not null default false
);
create index if not exists partidas_puntos on top.partidas (puntos desc) where fin is not null and not oculta;
create index if not exists partidas_inicio on top.partidas (inicio);
create index if not exists partidas_jugador on top.partidas (jugador, inicio);
create table if not exists top.prohibidas (palabra text primary key);
alter table top.partidas enable row level security;
alter table top.prohibidas enable row level security;
insert into top.prohibidas values ('puta'), ('puto'), ('mierda'), ('verga'), ('vagina'), ('porno'), ('hitler'), ('nazi'),
	('maricon'), ('culiao'), ('weon'), ('conchetu'), ('pendejo'), ('nigger'), ('nigga'), ('fuck'), ('shit'), ('bitch'), ('cunt'),
	('admin'), ('ganadev') on conflict do nothing;

-- Presupuesto de amenaza de cada oleada en el juego (data/waves + 20 % desde la 9).
create or replace function top.presupuesto(w int) returns numeric language sql immutable set search_path = '' as $$
	select case when w <= 8 then (array[10,16,20,26,32,38,46,56])[w]::numeric else 56 * power(1.2::numeric, w - 8) end;
$$;

-- Máximo posible hasta la oleada w: toda la amenaza en el enemigo que más puntúa (20 por punto), con la cadena
-- al tope (x2), el Coloso cada 5, bonos y tiempo. Con 30 % de margen.
create or replace function top.maximo(w int) returns numeric language sql immutable set search_path = '' as $$
	select 1.3 * sum(top.presupuesto(i) * 20 * i * 2 + case when i % 5 = 0 then 1500 * i * 2 else 0 end + 240 * i) from generate_series(1, w) i;
$$;

create or replace function top.desde(p_periodo text) returns timestamptz language sql stable set search_path = '' as $$
	select case p_periodo
		when 'hoy' then date_trunc('day', now() at time zone 'America/Santiago') at time zone 'America/Santiago'
		when 'semana' then date_trunc('week', now() at time zone 'America/Santiago') at time zone 'America/Santiago'
		else '-infinity'::timestamptz end;
$$;

-- Un puesto por jugador: su mejor partida del período.
create or replace function top.tabla(p_periodo text) returns table (n bigint, jugador uuid, apodo text, chasis text, oleada int, puntos int, segundos int)
language sql stable set search_path = '' as $$
	select row_number() over (order by m.puntos desc, m.fin), m.jugador, m.apodo, m.chasis, m.oleada, m.puntos, m.segundos
	from (select distinct on (p.jugador) p.* from top.partidas p
		where p.fin is not null and not p.oculta and p.fin >= top.desde(p_periodo)
		order by p.jugador, p.puntos desc, p.fin) m;
$$;

create or replace function public.top_empezar(p_jugador uuid, p_version text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
	if p_jugador is null or length(coalesce(p_version, '')) not between 1 and 40 then
		return jsonb_build_object('ok', false, 'error', 'datos');
	end if;
	-- Topes por equipo y en total, para que nadie pueda llenar la base gratuita.
	if (select count(*) from top.partidas where jugador = p_jugador and inicio > now() - interval '1 day') >= 150
		or (select count(*) from top.partidas where inicio > now() - interval '1 day') >= 20000 then
		return jsonb_build_object('ok', false, 'error', 'lleno');
	end if;
	if random() < 0.02 then
		delete from top.partidas where fin is null and inicio < now() - interval '1 day';
	end if;
	insert into top.partidas (jugador, version) values (p_jugador, p_version) returning partida into v_id;
	return jsonb_build_object('ok', true, 'partida', v_id);
end $$;

create or replace function public.top_enviar(p_partida uuid, p_jugador uuid, p_apodo text, p_chasis text, p_oleada int, p_puntos int,
	p_bajas int, p_segundos int, p_equipo text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v top.partidas; v_apodo text; v_plano text;
begin
	v_apodo := btrim(regexp_replace(coalesce(p_apodo, ''), '\s+', ' ', 'g'));
	v_plano := translate(lower(v_apodo), 'áéíóúü013457 _.-', 'aeiouuoieast');
	if v_apodo !~ '^[A-Za-z0-9ÁÉÍÓÚÜÑáéíóúüñ _.-]{3,14}$'
		or exists (select 1 from top.prohibidas q where position(q.palabra in v_plano) > 0) then
		return jsonb_build_object('ok', false, 'error', 'apodo');
	end if;
	select * into v from top.partidas where partida = p_partida and jugador = p_jugador for update;
	if not found then
		return jsonb_build_object('ok', false, 'error', 'partida');
	end if;
	if v.fin is null then
		-- El tiempo de combate no puede superar el que pasó de verdad, ni los puntos el máximo de esa oleada.
		if coalesce(p_oleada, 0) not between 1 and 60 or coalesce(p_puntos, 0) < 1 or coalesce(p_bajas, -1) < 0
			or coalesce(p_segundos, -1) < (p_oleada - 1) * 5
			or p_segundos > extract(epoch from now() - v.inicio) + 10
			or p_puntos > top.maximo(p_oleada)
			or p_bajas > (select sum(top.presupuesto(i)) * 1.5 + 60 from generate_series(1, p_oleada) i)
			or coalesce(p_chasis, '') !~ '^[a-z0-9_]{2,30}$'
			or coalesce(p_equipo, '') not in ('celular', 'navegador', 'app') then
			return jsonb_build_object('ok', false, 'error', 'datos');
		end if;
		update top.partidas set fin = now(), apodo = v_apodo, chasis = p_chasis, oleada = p_oleada, puntos = p_puntos, bajas = p_bajas,
			segundos = p_segundos, equipo = p_equipo where partida = p_partida;
	end if;
	return jsonb_build_object('ok', true,
		'puesto_hoy', (select t.n from top.tabla('hoy') t where t.jugador = p_jugador),
		'puesto', (select t.n from top.tabla('siempre') t where t.jugador = p_jugador));
end $$;

-- Los 10 primeros y el puesto de quien pregunta. Nunca devuelve el número de otro jugador.
create or replace function public.top_leer(p_periodo text, p_jugador uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_filas jsonb; v_mio jsonb;
begin
	if coalesce(p_periodo, '') not in ('hoy', 'semana', 'siempre') then
		return jsonb_build_object('ok', false, 'error', 'datos');
	end if;
	with t as materialized (select * from top.tabla(p_periodo)),
	f as (select t.n, (t.jugador is not distinct from p_jugador) as yo, to_jsonb(t) - 'jugador' as j from t)
	select coalesce(jsonb_agg(f.j || jsonb_build_object('yo', f.yo) order by f.n) filter (where f.n <= 10), '[]'::jsonb),
		(jsonb_agg(f.j || jsonb_build_object('yo', true)) filter (where f.yo)) -> 0
	into v_filas, v_mio from f;
	return jsonb_build_object('ok', true, 'filas', v_filas, 'mio', v_mio);
end $$;

revoke execute on all functions in schema top from public;
revoke execute on function public.top_empezar(uuid, text), public.top_enviar(uuid, uuid, text, text, int, int, int, int, text),
	public.top_leer(text, uuid) from public;
grant execute on function public.top_empezar(uuid, text), public.top_enviar(uuid, uuid, text, text, int, int, int, int, text),
	public.top_leer(text, uuid) to anon, authenticated;
