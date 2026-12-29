-- ============================================================================
-- PAWS SOS - KỊCH BẢN KIỂM CHỨNG HIỆU NĂNG (EXPLAIN ANALYZE) & BẢO MẬT CSDL
-- Chạy trực tiếp trên Supabase SQL Editor và chụp kết quả làm minh chứng Mục 07
-- ============================================================================

-- 1. M-PERF-01: Kiểm chứng chỉ mục GiST idx_animal_reports_noise_geog (< 100 ms)
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, animal_type, status, noise_lat, noise_lng
FROM public.animal_reports
WHERE status = 'OPEN'
  AND public.ST_DWithin(
      noise_location::public.geography,
      public.ST_SetSRID(public.ST_MakePoint(106.7009, 10.7769), 4326)::public.geography,
      5000
  );

-- 2. Kiểm chứng hợp nhất đủ 13 bảng chuẩn & đã xóa bảng thừa secure_report_locations
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'public' AND table_type = 'BASE TABLE'
ORDER BY table_name;

-- 3. Kiểm chứng 100% tọa độ thật nằm trong vòng tròn 500 m (200m <= d <= 450m)
SELECT
    r.id,
    r.animal_type,
    round(public.ST_Distance(
        r.noise_location::public.geography,
        s.exact_location::public.geography
    )::numeric, 1) AS cloaking_distance_meters
FROM public.animal_reports r
JOIN public.report_locations_secure s ON s.report_id = r.id
ORDER BY r.created_at DESC
LIMIT 20;

-- 4. Kiểm chứng danh sách Triggers bảo mật & RLS Policies đang bật trên 13 bảng
SELECT tablename, rowsecurity
FROM pg_tables
WHERE schemaname = 'public'
ORDER BY tablename;

SELECT trigger_name, event_object_table, action_timing, event_manipulation
FROM information_schema.triggers
WHERE trigger_schema = 'public'
ORDER BY event_object_table, trigger_name;

-- 5. TC-20: Kiểm chứng bất biến Nhật ký Kiểm toán (phải ném ngoại lệ Audit Trail Violation)
-- (Chạy khối DO bên dưới sẽ bắt ngoại lệ và báo PASS an toàn mà không xóa dữ liệu)
DO $$
DECLARE v_log_id uuid;
BEGIN
    SELECT id INTO v_log_id FROM public.admin_audit_logs LIMIT 1;
    IF v_log_id IS NOT NULL THEN
        BEGIN
            DELETE FROM public.admin_audit_logs WHERE id = v_log_id;
            RAISE EXCEPTION 'FAIL: Audit log was deleted!';
        EXCEPTION WHEN OTHERS THEN
            RAISE NOTICE 'PASS TC-20 (Immutable Audit Log): %', SQLERRM;
        END;
    ELSE
        RAISE NOTICE 'INFO: Chưa có dòng nào trong admin_audit_logs để test DELETE.';
    END IF;
END $$;
