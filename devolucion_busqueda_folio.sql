-- Busqueda de ventas por folio para devoluciones.
--
-- Problema: el folio que se imprime en el ticket son los ultimos 8 caracteres
-- del uuid de la venta, asi que no se puede filtrar desde la API (PostgREST no
-- compara patrones contra una columna uuid). Por eso la app recorria ventas del
-- lado del cliente y tenia que limitarse a unos pocos dias y a una sola tienda:
-- un ticket mas viejo, o de otra tienda, nunca aparecia.
--
-- Solucion: que la busqueda la resuelva la base.
--   * idx_sales_folio          -> indice sobre el folio calculado
--   * buscar_ventas_por_folio  -> devuelve los ids que coinciden
--
-- No filtra por tienda a proposito: la devolucion siempre se aplica a la tienda
-- de la venta, y los empleados se mueven entre tiendas (Bodega / Hidalgo).
--
-- Aplicado en produccion el 2026-12-23.

-- CONCURRENTLY: no bloquea la tabla, se puede correr con las tiendas vendiendo.
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_sales_folio
ON sales ((upper(right(replace(id::text, '-', ''), 8))));

CREATE OR REPLACE FUNCTION public.buscar_ventas_por_folio(p_folio text, p_limite int DEFAULT 20)
RETURNS TABLE (venta_id uuid)
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_folio  text := upper(btrim(coalesce(p_folio, '')));
  v_limite int  := greatest(1, least(coalesce(p_limite, 20), 50));
BEGIN
  -- El folio es la cola de 8 caracteres de un uuid: solo acepta hexadecimal.
  -- Cualquier otra cosa no devuelve nada.
  IF v_folio !~ '^[0-9A-F]{1,8}$' THEN
    RETURN;
  END IF;

  IF length(v_folio) = 8 THEN
    -- Folio completo: coincidencia exacta, usa idx_sales_folio.
    RETURN QUERY
      SELECT v.id
      FROM sales v
      WHERE upper(right(replace(v.id::text, '-', ''), 8)) = v_folio
        AND v.total > 0
      ORDER BY v.sale_date DESC
      LIMIT v_limite;
  ELSE
    -- Folio parcial: recorre la tabla, pero es una busqueda manual y ocasional.
    RETURN QUERY
      SELECT v.id
      FROM sales v
      WHERE upper(right(replace(v.id::text, '-', ''), 8)) LIKE '%' || v_folio || '%'
        AND v.total > 0
      ORDER BY v.sale_date DESC
      LIMIT v_limite;
  END IF;
END;
$$;

GRANT EXECUTE ON FUNCTION public.buscar_ventas_por_folio(text, int) TO anon, authenticated, service_role;

COMMENT ON FUNCTION public.buscar_ventas_por_folio(text, int) IS
'Devuelve los ids de las ventas cuyo folio (ultimos 8 caracteres del uuid) coincide. Sin limite de fecha ni de tienda: la devolucion se aplica a la tienda de la venta.';
