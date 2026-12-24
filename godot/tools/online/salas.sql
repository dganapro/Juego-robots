-- Salas en línea de Escuadrón Gaviota (proyecto Supabase "gaviota-salas").
-- Solo presenta a los jugadores entre sí: la partida viaja directa entre equipos (WebRTC).
-- El juego llama a 4 funciones; las tablas están en un esquema que la API no publica.
create schema if not exists salas;

create table if not exists salas.rooms (
	code text primary key,
	version text not null,
	created_at timestamptz not null default now(),
	seen_at timestamptz not null default now(),
	joins int not null default 0
);
create table if not exists salas.members (
	code text not null references salas.rooms(code) on delete cascade,
	peer int not null,
	secret uuid not null default gen_random_uuid(),
	primary key (code, peer)
);
create table if not exists salas.signals (
	id bigint generated always as identity primary key,
	code text not null references salas.rooms(code) on delete cascade,
	to_peer int not null,
	from_peer int not null,
	data jsonb not null
);
create index if not exists signals_inbox on salas.signals (code, to_peer, id);
create index if not exists rooms_seen on salas.rooms (seen_at);
alter table salas.rooms enable row level security;
alter table salas.members enable row level security;
alter table salas.signals enable row level security;
revoke all on schema salas from public, anon, authenticated;

-- Crea una sala y devuelve su código de 6 cifras.
create or replace function public.sala_crear(p_version text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_code text; v_secret uuid;
begin
	if p_version is null or length(p_version) not between 1 and 40 then
		return jsonb_build_object('ok', false, 'error', 'datos');
	end if;
	delete from salas.rooms where seen_at < now() - interval '90 seconds' or created_at < now() - interval '12 hours';
	if (select count(*) from salas.rooms) >= 2000 then
		return jsonb_build_object('ok', false, 'error', 'lleno');
	end if;
	for i in 1..20 loop
		v_code := lpad(floor(random() * 1000000)::int::text, 6, '0');
		insert into salas.rooms (code, version) values (v_code, p_version) on conflict do nothing;
		if found then
			insert into salas.members (code, peer) values (v_code, 1) returning secret into v_secret;
			return jsonb_build_object('ok', true, 'code', v_code, 'secret', v_secret, 'peer', 1);
		end if;
	end loop;
	return jsonb_build_object('ok', false, 'error', 'lleno');
end $$;

-- Pide entrar: comprueba que la sala exista y que la versión sea la misma.
create or replace function public.sala_entrar(p_code text, p_version text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_room salas.rooms; v_peer int; v_secret uuid;
begin
	perform pg_advisory_xact_lock(hashtext('sala' || coalesce(p_code, '')));
	select * into v_room from salas.rooms where code = p_code and seen_at > now() - interval '90 seconds';
	if not found then
		return jsonb_build_object('ok', false, 'error', 'no_existe');
	end if;
	if v_room.version is distinct from p_version then
		return jsonb_build_object('ok', false, 'error', 'version');
	end if;
	if v_room.joins >= 100 then
		return jsonb_build_object('ok', false, 'error', 'lleno');
	end if;
	update salas.rooms set joins = joins + 1 where code = p_code;
	loop
		v_peer := 2 + floor(random() * 2000000000)::int;
		insert into salas.members (code, peer) values (p_code, v_peer) on conflict do nothing returning secret into v_secret;
		exit when v_secret is not null;
	end loop;
	insert into salas.signals (code, to_peer, from_peer, data) values (p_code, 1, v_peer, '{"k":"join"}');
	return jsonb_build_object('ok', true, 'secret', v_secret, 'peer', v_peer);
end $$;

-- Deja los mensajes de salida y recoge los pendientes (id > p_after). Solo entre anfitrión e invitado.
create or replace function public.sala_sync(p_code text, p_secret uuid, p_after bigint, p_out jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_peer int; v_in jsonb;
begin
	perform pg_advisory_xact_lock(hashtext('sala' || coalesce(p_code, '')));
	select peer into v_peer from salas.members where code = p_code and secret = p_secret;
	if not found then
		return jsonb_build_object('ok', false, 'error', 'no_existe');
	end if;
	if p_out is not null and (jsonb_typeof(p_out) <> 'array' or jsonb_array_length(p_out) > 60 or length(p_out::text) > 60000) then
		return jsonb_build_object('ok', false, 'error', 'datos');
	end if;
	if v_peer = 1 then
		update salas.rooms set seen_at = now() where code = p_code;
	end if;
	delete from salas.signals where code = p_code and to_peer = v_peer and id <= p_after;
	if (select count(*) from salas.signals where code = p_code) < 600 then
		insert into salas.signals (code, to_peer, from_peer, data)
		select p_code, m.peer, v_peer, o.value -> 'd'
		from jsonb_array_elements(coalesce(p_out, '[]'::jsonb)) with ordinality as o(value, n)
		join salas.members m on m.code = p_code and m.peer::text = o.value ->> 'to'
		where (v_peer = 1) <> (m.peer = 1) and o.value -> 'd' is not null
		order by o.n;
	end if;
	select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'from', s.from_peer, 'd', s.data) order by s.id), '[]'::jsonb) into v_in
	from (select * from salas.signals where code = p_code and to_peer = v_peer and id > p_after order by id limit 100) s;
	return jsonb_build_object('ok', true, 'in', v_in);
end $$;

-- El anfitrión cierra la sala.
create or replace function public.sala_cerrar(p_code text, p_secret uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
	delete from salas.rooms r using salas.members m
	where r.code = p_code and m.code = r.code and m.peer = 1 and m.secret = p_secret;
	return jsonb_build_object('ok', found);
end $$;

revoke execute on function public.sala_crear(text), public.sala_entrar(text, text),
	public.sala_sync(text, uuid, bigint, jsonb), public.sala_cerrar(text, uuid) from public;
grant execute on function public.sala_crear(text), public.sala_entrar(text, text),
	public.sala_sync(text, uuid, bigint, jsonb), public.sala_cerrar(text, uuid) to anon, authenticated;
