begin;

-- 1. Add 2 Organizations
INSERT INTO public.organizations (id, name, contact_email, phone)
VALUES 
('10000000-0000-4000-8000-000000000001', 'Red Crescent Malaysia', 'ops@redcrescent.org.my', '+60312345678'),
('10000000-0000-4000-8000-000000000002', 'Mercy Malaysia', 'relief@mercy.org.my', '+60387654321')
ON CONFLICT (id) DO NOTHING;

-- 2. Add 3 Shelters with capacity
INSERT INTO public.shelters (id, org_id, name, address, latitude, longitude, capacity, current_occupancy, status)
VALUES
('20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', 'SMK Shah Alam Shelter', 'Shah Alam, Selangor', 3.0738, 101.5183, 300, 120, 'open'),
('20000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', 'Dewan Klang', 'Klang, Selangor', 3.0449, 101.4456, 200, 200, 'full'),
('20000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000002', 'PJ Community Hall', 'Petaling Jaya, Selangor', 3.1073, 101.6067, 150, 45, 'open')
ON CONFLICT (id) DO NOTHING;

-- 3. Add 20 Stock Items (Across 6 categories: Food, Water, Medical, Sanitation, Clothing, Tools)
-- 3 of them are below minimum threshold (quantity < minimum_threshold)
INSERT INTO public.stock_items (id, shelter_id, name, category, quantity, minimum_threshold, unit)
VALUES 
-- Food (4 items)
('30000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', 'Rice', 'Food', 500, 100, 'kg'),
('30000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000001', 'Canned Food', 'Food', 50, 200, 'cans'), -- LOW STOCK
('30000000-0000-4000-8000-000000000003', '20000000-0000-4000-8000-000000000001', 'Baby Formula', 'Food', 80, 30, 'boxes'),
('30000000-0000-4000-8000-000000000004', '20000000-0000-4000-8000-000000000002', 'Biscuits', 'Food', 300, 100, 'packs'),
-- Water (3 items)
('30000000-0000-4000-8000-000000000005', '20000000-0000-4000-8000-000000000001', 'Bottled Water 1.5L', 'Water', 1000, 500, 'bottles'),
('30000000-0000-4000-8000-000000000006', '20000000-0000-4000-8000-000000000002', 'Bottled Water 500ml', 'Water', 2000, 500, 'bottles'),
('30000000-0000-4000-8000-000000000007', '20000000-0000-4000-8000-000000000003', 'Water Purification Tablets', 'Water', 20, 50, 'packs'), -- LOW STOCK
-- Medical (3 items)
('30000000-0000-4000-8000-000000000008', '20000000-0000-4000-8000-000000000001', 'First Aid Kits', 'Medical', 40, 10, 'kits'),
('30000000-0000-4000-8000-000000000009', '20000000-0000-4000-8000-000000000002', 'Paracetamol', 'Medical', 500, 100, 'strips'),
('30000000-0000-4000-8000-000000000010', '20000000-0000-4000-8000-000000000003', 'Bandages', 'Medical', 150, 50, 'rolls'),
-- Sanitation (4 items)
('30000000-0000-4000-8000-000000000011', '20000000-0000-4000-8000-000000000001', 'Toothbrushes', 'Sanitation', 500, 100, 'pcs'),
('30000000-0000-4000-8000-000000000012', '20000000-0000-4000-8000-000000000002', 'Soap', 'Sanitation', 50, 100, 'bars'), -- LOW STOCK
('30000000-0000-4000-8000-000000000013', '20000000-0000-4000-8000-000000000003', 'Sanitary Pads', 'Sanitation', 300, 50, 'packs'),
('30000000-0000-4000-8000-000000000014', '20000000-0000-4000-8000-000000000001', 'Diapers (Adult)', 'Sanitation', 100, 40, 'packs'),
-- Clothing (3 items)
('30000000-0000-4000-8000-000000000015', '20000000-0000-4000-8000-000000000002', 'Blankets', 'Clothing', 250, 100, 'pcs'),
('30000000-0000-4000-8000-000000000016', '20000000-0000-4000-8000-000000000003', 'T-Shirts (Adult)', 'Clothing', 400, 100, 'pcs'),
('30000000-0000-4000-8000-000000000017', '20000000-0000-4000-8000-000000000001', 'Children Clothing', 'Clothing', 150, 50, 'sets'),
-- Tools (3 items)
('30000000-0000-4000-8000-000000000018', '20000000-0000-4000-8000-000000000002', 'Flashlights', 'Tools', 80, 20, 'pcs'),
('30000000-0000-4000-8000-000000000019', '20000000-0000-4000-8000-000000000003', 'Batteries (AA)', 'Tools', 200, 50, 'packs'),
('30000000-0000-4000-8000-000000000020', '20000000-0000-4000-8000-000000000001', 'Extension Cords', 'Tools', 30, 10, 'pcs')
ON CONFLICT (id) DO NOTHING;

-- 4. Add 4 Area Needs
INSERT INTO public.area_needs (id, shelter_id, need_type, description, urgency, status)
VALUES 
('40000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', 'Food', 'Need more canned food for dinner tonight.', 'high', 'open'),
('40000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000002', 'Sanitation', 'Running low on soap and shampoo.', 'medium', 'open'),
('40000000-0000-4000-8000-000000000003', '20000000-0000-4000-8000-000000000003', 'Medical', 'Need insulin for diabetic evacuees.', 'critical', 'open'),
('40000000-0000-4000-8000-000000000004', '20000000-0000-4000-8000-000000000001', 'Clothing', 'Need blankets for the night.', 'high', 'open')
ON CONFLICT (id) DO NOTHING;

-- 5. Add 3 Pledges
INSERT INTO public.pledges (id, need_id, donor_name, quantity, status)
VALUES 
('50000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001', 'Ahmad Bin Ali', 50, 'pending'),
('50000000-0000-4000-8000-000000000002', '40000000-0000-4000-8000-000000000002', 'Siti Nurhaliza', 20, 'in_transit'),
('50000000-0000-4000-8000-000000000003', '40000000-0000-4000-8000-000000000003', 'Dr. Tan Clinic', 10, 'delivered')
ON CONFLICT (id) DO NOTHING;

-- 6. Add 1 Convoy with Driver
INSERT INTO public.convoys (id, shelter_id, driver_name, vehicle_plate, status)
VALUES 
('60000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', 'Raju a/l Kumar', 'WXY 1234', 'en_route')
ON CONFLICT (id) DO NOTHING;

-- 7. Add 10 Anonymous Households
INSERT INTO public.households (id, shelter_id, code, head_of_household, num_adults, num_children, is_anonymous)
VALUES 
('70000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', 'HH-8401', 'Anonymous', 2, 1, true),
('70000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000001', 'HH-8402', 'Anonymous', 1, 0, true),
('70000000-0000-4000-8000-000000000003', '20000000-0000-4000-8000-000000000001', 'HH-8403', 'Anonymous', 2, 3, true),
('70000000-0000-4000-8000-000000000004', '20000000-0000-4000-8000-000000000002', 'HH-8404', 'Anonymous', 1, 1, true),
('70000000-0000-4000-8000-000000000005', '20000000-0000-4000-8000-000000000002', 'HH-8405', 'Anonymous', 3, 0, true),
('70000000-0000-4000-8000-000000000006', '20000000-0000-4000-8000-000000000002', 'HH-8406', 'Anonymous', 2, 2, true),
('70000000-0000-4000-8000-000000000007', '20000000-0000-4000-8000-000000000002', 'HH-8407', 'Anonymous', 1, 0, true),
('70000000-0000-4000-8000-000000000008', '20000000-0000-4000-8000-000000000003', 'HH-8408', 'Anonymous', 2, 1, true),
('70000000-0000-4000-8000-000000000009', '20000000-0000-4000-8000-000000000003', 'HH-8409', 'Anonymous', 4, 0, true),
('70000000-0000-4000-8000-000000000010', '20000000-0000-4000-8000-000000000003', 'HH-8410', 'Anonymous', 1, 2, true)
ON CONFLICT (id) DO NOTHING;

-- 8. Add 2 Chat Channels
INSERT INTO public.chat_channels (id, shelter_id, name, description)
VALUES 
('80000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', 'General Announcements', 'Main channel for all evacuees'),
('80000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000001', 'Medical Requests', 'For urgent medical needs only')
ON CONFLICT (id) DO NOTHING;

commit;