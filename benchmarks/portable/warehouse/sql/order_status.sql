DECLARE
    warehouse integer := (p_data->>'customerWarehouseId')::integer;
    district integer := (p_data->>'customerDistrictId')::integer;
    buyer integer := (p_data->>'customerId')::integer;
    result jsonb;
BEGIN
    SELECT jsonb_build_object('balance',c.balance,'orderId',o.id,'createdAt',o.created_at,'carrierId',o.carrier_id,
        'lines',coalesce((
            SELECT jsonb_agg(jsonb_build_object('itemId',l.item_id,'supplyWarehouseId',l.supply_warehouse_id,
                       'quantity',l.quantity,'amount',l.amount,'deliveredAt',l.delivered_at) ORDER BY l.position)
            FROM oltp.order_line l WHERE (l.warehouse_id,l.district_id,l.order_id)=(warehouse,district,o.id)
        ),'[]'::jsonb))
    INTO STRICT result
    FROM oltp.customer c
    LEFT JOIN LATERAL (
        SELECT o.* FROM oltp.customer_order o
        WHERE (o.warehouse_id,o.district_id,o.customer_id)=(warehouse,district,buyer)
        ORDER BY o.id DESC LIMIT 1
    ) o ON true
    WHERE (c.warehouse_id,c.district_id,c.id)=(warehouse,district,buyer);
    RETURN p_data || result;
END
