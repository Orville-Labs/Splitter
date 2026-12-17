-- Store a CLAIM expense's total purchasable units instead of asking users
-- to enter a rounded price per unit. Keep unit_price for reading legacy
-- expenses until they are edited into the new format.
alter table public.expenses
  add column if not exists total_units integer check (total_units is null or total_units > 0);

create or replace function public.create_expense(
  p_space_id uuid,
  p_payer_id uuid,
  p_amount numeric,
  p_split_type text,
  p_unit_price numeric,
  p_total_units integer,
  p_expense_date date,
  p_note text,
  p_category_ids uuid[],
  p_participant_ids uuid[],
  p_shares jsonb
)
returns uuid
language plpgsql
set search_path = public
as $$
declare
  v_expense_id uuid;
begin
  insert into public.expenses (
    space_id, payer_id, amount, split_type, unit_price, total_units, expense_date, note
  )
  values (
    p_space_id, p_payer_id, p_amount, p_split_type, p_unit_price, p_total_units,
    p_expense_date, coalesce(p_note, '')
  )
  returning id into v_expense_id;

  if p_category_ids is not null and array_length(p_category_ids, 1) > 0 then
    insert into public.expense_categories (expense_id, category_id)
    select v_expense_id, cid from unnest(p_category_ids) as cid;
  end if;

  if p_split_type = 'EQUAL' and p_participant_ids is not null then
    insert into public.expense_participants (expense_id, member_id)
    select v_expense_id, mid from unnest(p_participant_ids) as mid;
  end if;

  if p_split_type = 'EXACT' and p_shares is not null then
    insert into public.expense_shares (expense_id, member_id, amount)
    select v_expense_id, (x.member_id)::uuid, (x.amount)::numeric
      from jsonb_to_recordset(p_shares) as x (member_id text, amount numeric);
  end if;

  return v_expense_id;
end;
$$;

revoke all on function public.create_expense(
  uuid, uuid, numeric, text, numeric, integer, date, text, uuid[], uuid[], jsonb
) from public;
grant execute on function public.create_expense(
  uuid, uuid, numeric, text, numeric, integer, date, text, uuid[], uuid[], jsonb
) to authenticated;

create or replace function public.update_expense(
  p_expense_id uuid,
  p_payer_id uuid,
  p_amount numeric,
  p_split_type text,
  p_unit_price numeric,
  p_total_units integer,
  p_expense_date date,
  p_note text,
  p_category_ids uuid[],
  p_participant_ids uuid[],
  p_shares jsonb
)
returns void
language plpgsql
set search_path = public
as $$
begin
  update public.expenses
     set payer_id = p_payer_id,
         amount = p_amount,
         split_type = p_split_type,
         unit_price = p_unit_price,
         total_units = p_total_units,
         expense_date = p_expense_date,
         note = coalesce(p_note, '')
   where id = p_expense_id;

  delete from public.expense_categories where expense_id = p_expense_id;
  delete from public.expense_participants where expense_id = p_expense_id;
  delete from public.expense_shares where expense_id = p_expense_id;

  if p_category_ids is not null and array_length(p_category_ids, 1) > 0 then
    insert into public.expense_categories (expense_id, category_id)
    select p_expense_id, cid from unnest(p_category_ids) as cid;
  end if;

  if p_split_type = 'EQUAL' and p_participant_ids is not null then
    insert into public.expense_participants (expense_id, member_id)
    select p_expense_id, mid from unnest(p_participant_ids) as mid;
  end if;

  if p_split_type = 'EXACT' and p_shares is not null then
    insert into public.expense_shares (expense_id, member_id, amount)
    select p_expense_id, (x.member_id)::uuid, (x.amount)::numeric
      from jsonb_to_recordset(p_shares) as x (member_id text, amount numeric);
  end if;
end;
$$;

revoke all on function public.update_expense(
  uuid, uuid, numeric, text, numeric, integer, date, text, uuid[], uuid[], jsonb
) from public;
grant execute on function public.update_expense(
  uuid, uuid, numeric, text, numeric, integer, date, text, uuid[], uuid[], jsonb
) to authenticated;
