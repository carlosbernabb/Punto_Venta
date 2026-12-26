-- Categoria INSUMOS: etiquetas, cajas y empaques que se manejan en inventario
-- (bodega, compras, transferencias, conteos) pero que nunca se venden.
-- La app (desde la version que incluye este cambio) los oculta de la busqueda
-- de venta, del escaner, del filtro de marcas, de las recetas y de la lista
-- de precios para clientes.
-- No cambia ninguna tabla. Se puede correr mas de una vez sin duplicar.

insert into public.categories (name, description)
select 'INSUMOS', 'Etiquetas, cajas y empaques. Solo inventario, no se venden.'
where not exists (
  select 1 from public.categories where upper(trim(name)) = 'INSUMOS'
);
