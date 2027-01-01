-- ============================================================================
-- PAWS SOS - COMPLETE SUPABASE UPDATE SCRIPT (TỔNG HỢP TOÀN BỘ TỪ LỖI 1 -> 7,
-- REAL USER AUTH/KYC/PROFILE, HYBRID SECURITY, ADMIN AUTH & FULL ADMIN PORTAL)
-- ============================================================================
-- Hướng dẫn sử dụng:
--   1. Mở Supabase Dashboard -> SQL Editor -> New Query
--   2. Dán toàn bộ nội dung file này và bấm RUN (an toàn chạy lại nhiều lần - Idempotent)
--   3. Trong Supabase Dashboard -> Authentication -> Providers -> Email:
--      Tắt "Confirm email" để Đăng ký User/Admin bằng SĐT/Email vào ứng dụng ngay lập tức.
--   4. Mã mời đăng ký Admin mặc định sau khi chạy script:  PAWS-ADMIN-2026
-- ============================================================================

-- ============================================================================
-- PHẦN 1: NÂNG CẤP SCHEMA, CỘT MỚI, BẢNG MỚI & STORAGE BUCKET
-- ============================================================================

-- 1.1 Lưu tọa độ xuất phát của Hiệp sĩ khi nhận ca (đối chiếu GPS khi hủy giữa đường)
ALTER TABLE public.animal_reports
    ADD COLUMN IF NOT EXISTS rescuer_start_lat double precision,
    ADD COLUMN IF NOT EXISTS rescuer_start_lng double precision;

-- 1.2 Lưu thống kê trễ hạn & chống trừ điểm trùng lặp cho theo dõi nhận nuôi 4 tuần
ALTER TABLE public.adoption_tracking
    ADD COLUMN IF NOT EXISTS overdue_penalty_count integer DEFAULT 0 NOT NULL,
    ADD COLUMN IF NOT EXISTS last_penalty_week integer DEFAULT 0 NOT NULL,
    ADD COLUMN IF NOT EXISTS missed_weeks integer[] DEFAULT '{}'::integer[] NOT NULL;

-- 1.3 Bảng Mã mời Đăng ký Quản trị viên (Admin Sign Up bảo mật)
CREATE TABLE IF NOT EXISTS public.admin_invite_codes (
    id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
    code text NOT NULL UNIQUE,
    max_uses integer DEFAULT 1 NOT NULL CHECK (max_uses > 0),
    current_uses integer DEFAULT 0 NOT NULL CHECK (current_uses >= 0),
    is_active boolean DEFAULT true NOT NULL,
    note text,
    created_by uuid REFERENCES public.users(id) ON DELETE SET NULL,
    expires_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT timezone('utc'::text, now()) NOT NULL
);

ALTER TABLE public.admin_invite_codes ENABLE ROW LEVEL SECURITY;

-- 1.4 Bảng Tham số Cấu hình Hệ thống Động (Admin điều chỉnh trực tiếp trên Admin Portal)
CREATE TABLE IF NOT EXISTS public.system_settings (
    key text PRIMARY KEY,
    value text NOT NULL,
    description text NOT NULL DEFAULT '',
    updated_by uuid REFERENCES public.users(id) ON DELETE SET NULL,
    updated_at timestamp with time zone DEFAULT timezone('utc'::text, now()) NOT NULL
);

ALTER TABLE public.system_settings ENABLE ROW LEVEL SECURITY;

-- 1.5 Seed dữ liệu cấu hình mặc định & Mã mời Admin Demo
INSERT INTO public.system_settings (key, value, description)
VALUES
    ('cancel_en_route_threshold_meters', '50', 'Ngưỡng khoảng cách (mét) xác định Hiệp sĩ đã di chuyển giữa đường khi hủy ca'),
    ('cancel_en_route_penalty_points', '-15', 'Số điểm tín nhiệm tự động trừ khi Hiệp sĩ hủy ca giữa đường (nhập số âm)'),
    ('adoption_overdue_penalty_points', '-10', 'Số điểm tín nhiệm tự động trừ cho mỗi tuần trễ hạn nộp ảnh nhận nuôi (nhập số âm)'),
    ('min_trust_score_to_rescue', '30', 'Điểm tín nhiệm tối thiểu để Hiệp sĩ được phép nhận ca cứu hộ'),
    ('complete_mission_max_distance_meters', '30', 'Khoảng cách tối đa (mét) từ vị trí gốc thú cưng để Hiệp sĩ được phép xác nhận đã đến nơi'),
    ('demo_mode_enabled', 'true', 'Bật chế độ Demo (1 tuần theo dõi = 2 phút; tắt = 7 ngày thực tế)')
ON CONFLICT (key) DO NOTHING;

INSERT INTO public.admin_invite_codes (code, max_uses, is_active, note)
VALUES ('PAWS-ADMIN-2026', 10, true, 'Mã mời Quản trị viên mặc định phục vụ khởi tạo & trình diễn bảo mật')
ON CONFLICT (code) DO NOTHING;

-- 1.6 Tạo Storage Bucket riêng cho tài liệu KYC (Private + Signed URL - OBS-06) & Ảnh đại diện (avatars)
INSERT INTO storage.buckets (id, name, public)
VALUES
    ('kyc_documents', 'kyc_documents', false),
    ('avatars', 'avatars', true)
ON CONFLICT (id) DO NOTHING;

-- Đảm bảo bucket tài liệu định danh CCCD luôn ở chế độ Private (kể cả khi đã tạo public trước đó)
UPDATE storage.buckets
SET public = false
WHERE id = 'kyc_documents';

DROP POLICY IF EXISTS "Authenticated upload kyc_documents" ON storage.objects;
CREATE POLICY "Authenticated upload kyc_documents"
    ON storage.objects FOR INSERT TO authenticated
    WITH CHECK (
        bucket_id = 'kyc_documents'
        AND (storage.foldername(name))[1] = auth.uid()::text
    );

DROP POLICY IF EXISTS "Read kyc_documents" ON storage.objects;
CREATE POLICY "Read kyc_documents"
    ON storage.objects FOR SELECT TO authenticated
    USING (
        bucket_id = 'kyc_documents'
        AND (
            (storage.foldername(name))[1] = auth.uid()::text
            OR public.is_admin()
        )
    );

DO $$
BEGIN

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE schemaname = 'storage' AND tablename = 'objects' AND policyname = 'Authenticated upload avatars'
    ) THEN
        CREATE POLICY "Authenticated upload avatars"
        ON storage.objects FOR INSERT TO authenticated
        WITH CHECK (bucket_id = 'avatars');
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE schemaname = 'storage' AND tablename = 'objects' AND policyname = 'Authenticated update avatars'
    ) THEN
        CREATE POLICY "Authenticated update avatars"
        ON storage.objects FOR UPDATE TO authenticated
        USING (bucket_id = 'avatars')
        WITH CHECK (bucket_id = 'avatars');
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE schemaname = 'storage' AND tablename = 'objects' AND policyname = 'Public read avatars'
    ) THEN
        CREATE POLICY "Public read avatars"
        ON storage.objects FOR SELECT TO public
        USING (bucket_id = 'avatars');
    END IF;
END $$;

-- ============================================================================
-- PHẦN 2: SỬA LỖI HÀM is_admin(), TRIGGER handle_new_user() & RLS POLICIES
-- ============================================================================

-- 2.1 Sửa lỗi COALESCE(false, EXISTS(...)) trong dumpv2.sql: đổi sang OR để luôn kiểm tra public.users
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT
        COALESCE((auth.jwt() -> 'app_metadata' ->> 'role') = 'admin', false)
        OR EXISTS (
            SELECT 1
            FROM public.users
            WHERE id = auth.uid()
              AND role = 'admin'
              AND account_status = 'active'
        );
$$;

-- Policy cho bảng mới admin_invite_codes & system_settings
DROP POLICY IF EXISTS "Admin_Manage_Invite_Codes" ON public.admin_invite_codes;
CREATE POLICY "Admin_Manage_Invite_Codes"
    ON public.admin_invite_codes
    FOR ALL TO authenticated
    USING (public.is_admin())
    WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "Public_Read_System_Settings" ON public.system_settings;
CREATE POLICY "Public_Read_System_Settings"
    ON public.system_settings
    FOR SELECT TO anon, authenticated
    USING (true);

DROP POLICY IF EXISTS "Admin_Write_System_Settings" ON public.system_settings;
CREATE POLICY "Admin_Write_System_Settings"
    ON public.system_settings
    FOR ALL TO authenticated
    USING (public.is_admin())
    WITH CHECK (public.is_admin());

-- 2.2 Siết chặt RLS xóa SOS (Lỗi 4): User thường chỉ được xóa ca của mình khi status = 'OPEN'; Admin xóa được mọi ca
DROP POLICY IF EXISTS "Cho phép chủ nhân xóa SOS" ON public.animal_reports;
CREATE POLICY "Cho phép chủ nhân xóa SOS"
    ON public.animal_reports
    FOR DELETE TO authenticated
    USING (
        (auth.uid() = reporter_id AND status = 'OPEN'::public.report_status)
        OR public.is_admin()
    );

-- 2.3 Trigger chống Reporter sửa báo cáo sau khi đã có Hiệp sĩ nhận ca hoặc tự đổi status trái phép
CREATE OR REPLACE FUNCTION public.trg_protect_report_client_mutations()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF current_user IN ('authenticated', 'anon') AND NOT public.is_admin() THEN
        -- Nếu người sửa là Reporter (không phải Rescuer): chỉ cho sửa nội dung khi ca đang OPEN và cấm tự đổi status
        IF auth.uid() = OLD.reporter_id AND (OLD.rescuer_id IS NULL OR auth.uid() != OLD.rescuer_id) THEN
            IF OLD.status != 'OPEN'::public.report_status THEN
                RAISE EXCEPTION 'Security Violation: Không thể chỉnh sửa báo cáo khi đã có Hiệp sĩ tiếp nhận hoặc đã đóng.';
            END IF;
            IF NEW.status IS DISTINCT FROM OLD.status OR NEW.rescuer_id IS DISTINCT FROM OLD.rescuer_id THEN
                RAISE EXCEPTION 'Security Violation: Người báo cáo không có quyền tự thay đổi trạng thái cứu hộ.';
            END IF;
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS protect_report_client_mutations ON public.animal_reports;
CREATE TRIGGER protect_report_client_mutations
    BEFORE UPDATE ON public.animal_reports
    FOR EACH ROW
    EXECUTE FUNCTION public.trg_protect_report_client_mutations();

-- 2.4 Hoàn thiện Trigger handle_new_user() cho đăng ký User & Admin (an toàn conflict, lưu cả email & phone)
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_phone text;
BEGIN
    v_phone := COALESCE(
        NULLIF(trim(NEW.phone), ''),
        NULLIF(trim(NEW.raw_user_meta_data->>'phone'), ''),
        '+84' || substr(replace(NEW.id::text, '-', ''), 1, 9)
    );

    INSERT INTO public.users (
        id,
        full_name,
        phone_number,
        email,
        password_hash,
        trust_score,
        is_kyc_verified,
        role,
        kyc_status,
        account_status
    )
    VALUES (
        NEW.id,
        COALESCE(NULLIF(trim(NEW.raw_user_meta_data->>'full_name'), ''), 'Thành viên Paws SOS'),
        v_phone,
        COALESCE(NULLIF(trim(NEW.raw_user_meta_data->>'email'), ''), NEW.email),
        'SUPABASE_AUTH_MANAGED',
        50,
        false,
        'reporter'::public.user_role,
        'unverified'::public.kyc_status_enum,
        'active'::public.account_status_enum
    )
    ON CONFLICT (id) DO NOTHING;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW
    EXECUTE FUNCTION public.handle_new_user();

-- ============================================================================
-- PHẦN 3: HÀM TIỆN ÍCH CHUNG (GIỜ SERVER, ĐỌC SYSTEM SETTINGS, AUTO RESTORE)
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_server_time()
RETURNS timestamp with time zone
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT timezone('utc'::text, now());
$$;

GRANT EXECUTE ON FUNCTION public.get_server_time() TO authenticated, anon;

CREATE OR REPLACE FUNCTION public.get_setting_int(p_key text, p_default integer)
RETURNS integer
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_raw text;
BEGIN
    SELECT value INTO v_raw FROM public.system_settings WHERE key = p_key;
    IF v_raw IS NULL THEN
        RETURN p_default;
    END IF;
    RETURN v_raw::integer;
EXCEPTION WHEN OTHERS THEN
    RETURN p_default;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_setting_bool(p_key text, p_default boolean)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_raw text;
BEGIN
    SELECT lower(trim(value)) INTO v_raw FROM public.system_settings WHERE key = p_key;
    IF v_raw IS NULL OR v_raw = '' THEN
        RETURN p_default;
    END IF;
    IF v_raw IN ('true', 't', '1', 'yes', 'on') THEN
        RETURN true;
    ELSIF v_raw IN ('false', 'f', '0', 'no', 'off') THEN
        RETURN false;
    END IF;
    RETURN p_default;
EXCEPTION WHEN OTHERS THEN
    RETURN p_default;
END;
$$;

-- Tự động khôi phục tài khoản suspended khi đã qua thời hạn suspended_until
CREATE OR REPLACE FUNCTION public.check_and_restore_suspended_user()
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid uuid := auth.uid();
    v_restored integer;
BEGIN
    IF v_uid IS NULL THEN RETURN false; END IF;

    UPDATE public.users
    SET account_status = 'active'::public.account_status_enum,
        suspended_until = NULL
    WHERE id = v_uid
      AND account_status = 'suspended'::public.account_status_enum
      AND suspended_until IS NOT NULL
      AND suspended_until <= timezone('utc'::text, now());

    GET DIAGNOSTICS v_restored = ROW_COUNT;

    IF v_restored > 0 THEN
        INSERT INTO public.user_penalties (user_id, admin_id, action_type, points_delta, reason)
        VALUES (v_uid, NULL, 'RESTORE_ACCOUNT', 0, 'Hệ thống tự động mở khóa tài khoản khi hết thời hạn đình chỉ.');
        RETURN true;
    END IF;

    RETURN false;
END;
$$;

GRANT EXECUTE ON FUNCTION public.check_and_restore_suspended_user() TO authenticated;

-- ============================================================================
-- PHẦN 4: XÁC THỰC ADMIN (INVITE CODE SIGN UP & SESSION AUDIT LOG)
-- ============================================================================

CREATE OR REPLACE FUNCTION public.verify_admin_invite_code(p_code text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.admin_invite_codes
        WHERE upper(trim(code)) = upper(trim(p_code))
          AND is_active = true
          AND current_uses < max_uses
          AND (expires_at IS NULL OR expires_at > timezone('utc'::text, now()))
    );
$$;

GRANT EXECUTE ON FUNCTION public.verify_admin_invite_code(text) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.claim_admin_role_with_invite(p_code text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid uuid := auth.uid();
    v_invite record;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Unauthorized: Cần phiên đăng nhập hợp lệ để kích hoạt mã mời Admin.';
    END IF;

    SELECT *
    INTO v_invite
    FROM public.admin_invite_codes
    WHERE upper(trim(code)) = upper(trim(p_code))
      AND is_active = true
      AND current_uses < max_uses
      AND (expires_at IS NULL OR expires_at > timezone('utc'::text, now()))
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invalid Invite Code: Mã mời Quản trị viên không hợp lệ hoặc đã hết lượt sử dụng.';
    END IF;

    UPDATE public.admin_invite_codes
    SET current_uses = current_uses + 1,
        is_active = CASE WHEN (current_uses + 1) >= max_uses THEN false ELSE is_active END
    WHERE id = v_invite.id;

    UPDATE public.users
    SET role = 'admin'::public.user_role,
        kyc_status = 'verified'::public.kyc_status_enum,
        is_kyc_verified = true,
        account_status = 'active'::public.account_status_enum,
        trust_score = GREATEST(COALESCE(trust_score, 50), 200)
    WHERE id = v_uid;

    INSERT INTO public.admin_audit_logs (admin_id, action, target_table, target_id, reason, new_data)
    VALUES (
        v_uid,
        'ADMIN_REGISTERED_WITH_INVITE',
        'admin_invite_codes',
        v_invite.id,
        'Đăng ký tài khoản Quản trị viên thành công bằng mã mời: ' || v_invite.code,
        jsonb_build_object('invite_code', v_invite.code, 'new_admin_id', v_uid)
    );

    RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.claim_admin_role_with_invite(text) TO authenticated;

CREATE OR REPLACE FUNCTION public.log_admin_session_event(p_action text, p_reason text DEFAULT NULL)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Forbidden: Chỉ Admin mới có quyền ghi nhật ký phiên quản trị.';
    END IF;

    INSERT INTO public.admin_audit_logs (admin_id, action, target_table, target_id, reason)
    VALUES (auth.uid(), COALESCE(NULLIF(trim(p_action), ''), 'ADMIN_LOGIN'), 'users', auth.uid(), p_reason);

    RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.log_admin_session_event(text, text) TO authenticated;

-- ============================================================================
-- PHẦN 5: USER KYC THỰC TẾ (submit_kyc_request -> báo Admin Realtime)
-- ============================================================================

CREATE OR REPLACE FUNCTION public.submit_kyc_request(
    p_id_card_number_hash text,
    p_front_id_image_url text,
    p_back_id_image_url text,
    p_selfie_image_url text,
    p_submitted_phone text
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid uuid := auth.uid();
    v_user record;
    v_req_id uuid;
    v_admin record;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Unauthorized: Vui lòng đăng nhập trước khi nộp KYC.';
    END IF;

    SELECT full_name, kyc_status, is_kyc_verified, account_status
    INTO v_user
    FROM public.users
    WHERE id = v_uid;

    IF v_user.account_status != 'active' THEN
        RAISE EXCEPTION 'Account Restricted: Tài khoản đang bị khóa hoặc đình chỉ.';
    END IF;

    IF v_user.is_kyc_verified OR v_user.kyc_status = 'verified' THEN
        RAISE EXCEPTION 'Already Verified: Tài khoản của bạn đã xác thực KYC thành công rồi.';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.kyc_requests
        WHERE user_id = v_uid AND status = 'pending'::public.kyc_status_enum
    ) THEN
        RAISE EXCEPTION 'Pending Review: Bạn đang có hồ sơ KYC chờ Quản trị viên duyệt.';
    END IF;

    INSERT INTO public.kyc_requests (
        user_id,
        id_card_number_hash,
        front_id_image_url,
        back_id_image_url,
        selfie_image_url,
        submitted_phone,
        status
    )
    VALUES (
        v_uid,
        trim(p_id_card_number_hash),
        trim(p_front_id_image_url),
        trim(p_back_id_image_url),
        trim(p_selfie_image_url),
        trim(p_submitted_phone),
        'pending'::public.kyc_status_enum
    )
    RETURNING id INTO v_req_id;

    UPDATE public.users
    SET kyc_status = 'pending'::public.kyc_status_enum
    WHERE id = v_uid;

    -- Thông báo Realtime tới tất cả Admin đang hoạt động có hồ sơ KYC mới
    FOR v_admin IN
        SELECT id FROM public.users WHERE role = 'admin' AND account_status = 'active'
    LOOP
        INSERT INTO public.notifications (user_id, title, body, type)
        VALUES (
            v_admin.id,
            'Hồ sơ KYC mới chờ duyệt 🪪',
            'Thành viên ' || COALESCE(v_user.full_name, 'Người dùng') || ' vừa nộp hồ sơ CCCD xác thực Hiệp sĩ.',
            'KYC'
        );
    END LOOP;

    RETURN v_req_id;
END;
$$;

GRANT EXECUTE ON FUNCTION public.submit_kyc_request(text, text, text, text, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_review_kyc(
    p_request_id uuid,
    p_decision public.kyc_status_enum,
    p_rejection_reason text DEFAULT NULL::text
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id uuid;
    v_old_score integer;
    v_new_score integer;
    v_delta integer;
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Forbidden: Chỉ Quản trị viên mới có quyền duyệt KYC.';
    END IF;

    IF p_decision NOT IN ('verified', 'rejected') THEN
        RAISE EXCEPTION 'Invalid Decision: Quyết định phải là verified hoặc rejected.';
    END IF;

    UPDATE public.kyc_requests
    SET status = p_decision,
        reviewed_by = auth.uid(),
        rejection_reason = p_rejection_reason,
        reviewed_at = timezone('utc'::text, now())
    WHERE id = p_request_id AND status = 'pending'
    RETURNING user_id INTO v_user_id;

    IF NOT FOUND THEN
        RETURN FALSE;
    END IF;

    IF p_decision = 'verified' THEN
        SELECT COALESCE(trust_score, 50)
        INTO v_old_score
        FROM public.users
        WHERE id = v_user_id
        FOR UPDATE;

        v_new_score := GREATEST(v_old_score, 100);
        v_delta := v_new_score - v_old_score;

        UPDATE public.users
        SET role = 'rescuer',
            kyc_status = 'verified',
            is_kyc_verified = true,
            trust_score = v_new_score
        WHERE id = v_user_id;

        IF v_delta > 0 THEN
            INSERT INTO public.user_penalties (
                user_id, admin_id, action_type, points_delta, reason
            )
            VALUES (
                v_user_id,
                auth.uid(),
                'TRUST_SCORE_BONUS',
                v_delta,
                'Xác thực CCCD (KYC) thành công - Nâng hạng Hiệp sĩ Cứu hộ (mốc tối thiểu 100 điểm).'
            );
        END IF;

        INSERT INTO public.notifications (user_id, title, body, type)
        VALUES (
            v_user_id,
            'Hồ sơ KYC đã được duyệt ✅',
            'Chúc mừng! Bạn đã trở thành Hiệp sĩ Cứu hộ chính thức của PawSOS.',
            'KYC'
        );
    ELSE
        UPDATE public.users
        SET kyc_status = 'rejected',
            is_kyc_verified = false
        WHERE id = v_user_id;

        INSERT INTO public.notifications (user_id, title, body, type)
        VALUES (
            v_user_id,
            'Hồ sơ KYC cần bổ sung ⚠️',
            'Hồ sơ chưa được duyệt. Lý do: ' || COALESCE(p_rejection_reason, 'Ảnh không rõ nét'),
            'KYC'
        );
    END IF;

    INSERT INTO public.admin_audit_logs (admin_id, action, target_table, target_id, reason, new_data)
    VALUES (
        auth.uid(),
        'REVIEW_KYC_' || upper(p_decision::text),
        'kyc_requests',
        p_request_id,
        p_rejection_reason,
        jsonb_build_object('user_id', v_user_id, 'decision', p_decision)
    );

    RETURN TRUE;
END;
$$;

-- ============================================================================
-- PHẦN 6: LỖI 5 & CƠ CHẾ LAI CỨU HỘ (POLAR NOISE, ACCEPT GPS, CANCEL EN-ROUTE)
-- ============================================================================

CREATE OR REPLACE FUNCTION public.create_emergency_report(
    p_animal_type text,
    p_conditions text[],
    p_description text,
    p_image_url text,
    p_lat double precision,
    p_lng double precision
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id uuid := auth.uid();
    v_account_status public.account_status_enum;
    v_report_id uuid;
    v_exact_geom public.geometry(Point, 4326);
    v_noise_geom public.geometry(Point, 4326);
    v_radius_meters double precision;
    v_bearing_radians double precision;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Unauthorized: Vui lòng đăng nhập trước khi gửi SOS.';
    END IF;

    SELECT account_status INTO v_account_status FROM public.users WHERE id = v_user_id;
    IF v_account_status IS DISTINCT FROM 'active'::public.account_status_enum THEN
        RAISE EXCEPTION 'Account Restricted: Tài khoản của bạn đang bị hạn chế, không thể tạo báo cáo mới.';
    END IF;

    v_exact_geom := public.ST_SetSRID(public.ST_MakePoint(p_lng, p_lat), 4326);

    -- Tọa độ cực r ∈ [200m, 450m]: 100% nằm trong vòng 500m, không bao giờ lộ tọa độ thật (< 200m)
    v_radius_meters := 200.0 + (random() * 250.0);
    v_bearing_radians := radians(random() * 360.0);

    v_noise_geom := public.ST_Project(
        v_exact_geom::public.geography,
        v_radius_meters,
        v_bearing_radians
    )::public.geometry;

    INSERT INTO public.animal_reports (
        reporter_id, animal_type, conditions, description, image_url,
        noise_location, noise_lat, noise_lng, status
    )
    VALUES (
        v_user_id, p_animal_type, p_conditions, p_description, p_image_url,
        v_noise_geom, public.ST_Y(v_noise_geom), public.ST_X(v_noise_geom), 'OPEN'
    )
    RETURNING id INTO v_report_id;

    INSERT INTO public.report_locations_secure (report_id, exact_location, exact_lat, exact_lng)
    VALUES (v_report_id, v_exact_geom, p_lat, p_lng);

    RETURN v_report_id;
END;
$$;

GRANT EXECUTE ON FUNCTION public.create_emergency_report(text, text[], text, text, double precision, double precision) TO authenticated;

DROP FUNCTION IF EXISTS public.accept_rescue_mission(uuid);

CREATE OR REPLACE FUNCTION public.accept_rescue_mission(
    p_report_id uuid,
    p_start_lat double precision DEFAULT NULL,
    p_start_lng double precision DEFAULT NULL
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_reporter_id uuid;
    v_is_verified boolean;
    v_account_status public.account_status_enum;
    v_trust_score integer;
    v_min_score integer := public.get_setting_int('min_trust_score_to_rescue', 30);
    v_has_ongoing boolean;
BEGIN
    SELECT is_kyc_verified, account_status, trust_score
    INTO v_is_verified, v_account_status, v_trust_score
    FROM public.users
    WHERE id = auth.uid();

    IF v_account_status != 'active' THEN
        RAISE EXCEPTION 'Account Restricted: Tài khoản của bạn đang bị khóa hoặc đình chỉ.';
    END IF;

    IF NOT COALESCE(v_is_verified, false) OR COALESCE(v_trust_score, 0) < v_min_score THEN
        RAISE EXCEPTION 'KYC Required: Bạn cần hoàn tất xác thực KYC và có điểm tín nhiệm >= % để nhận ca cứu hộ.', v_min_score;
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.animal_reports
        WHERE rescuer_id = auth.uid() AND status = 'IN_PROGRESS'
    ) INTO v_has_ongoing;

    IF v_has_ongoing THEN
        RAISE EXCEPTION 'Mission Conflict: Bạn đang có một ca cứu hộ chưa hoàn tất. Vui lòng hoàn thành hoặc hủy ca hiện tại trước.';
    END IF;

    SELECT reporter_id INTO v_reporter_id
    FROM public.animal_reports
    WHERE id = p_report_id AND status = 'OPEN'
    FOR UPDATE;

    IF NOT FOUND THEN
        RETURN FALSE;
    END IF;

    IF v_reporter_id = auth.uid() THEN
        RAISE EXCEPTION 'Cheating Detected: Bạn không thể tự nhận ca cứu hộ của chính mình!';
    END IF;

    UPDATE public.animal_reports
    SET status = 'IN_PROGRESS',
        rescuer_id = auth.uid(),
        claimed_at = timezone('utc'::text, now()),
        rescuer_start_lat = p_start_lat,
        rescuer_start_lng = p_start_lng
    WHERE id = p_report_id;

    RETURN TRUE;
END;
$$;

GRANT EXECUTE ON FUNCTION public.accept_rescue_mission(uuid, double precision, double precision) TO authenticated;

CREATE OR REPLACE FUNCTION public.cancel_rescue_mission(
    p_report_id uuid,
    p_cancel_lat double precision DEFAULT NULL,
    p_cancel_lng double precision DEFAULT NULL,
    p_fallback_start_lat double precision DEFAULT NULL,
    p_fallback_start_lng double precision DEFAULT NULL,
    p_reason text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id uuid := auth.uid();
    v_report record;
    v_start_lat double precision;
    v_start_lng double precision;
    v_moved_meters double precision := 0;
    v_threshold double precision := public.get_setting_int('cancel_en_route_threshold_meters', 50);
    v_cfg_penalty integer := public.get_setting_int('cancel_en_route_penalty_points', -15);
    v_min_score integer := public.get_setting_int('min_trust_score_to_rescue', 30);
    v_is_en_route boolean := false;
    v_penalty_points integer := 0;
    v_new_score integer := 0;
    v_penalty_reason text;
    v_action_type text;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Unauthorized: Chưa đăng nhập.';
    END IF;

    SELECT id, reporter_id, rescuer_id, animal_type, status, rescuer_start_lat, rescuer_start_lng
    INTO v_report
    FROM public.animal_reports
    WHERE id = p_report_id
      AND status = 'IN_PROGRESS'
      AND rescuer_id = v_user_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Forbidden: Ca cứu hộ không tồn tại, không ở trạng thái IN_PROGRESS hoặc không thuộc quyền của bạn.';
    END IF;

    v_start_lat := COALESCE(v_report.rescuer_start_lat, p_fallback_start_lat);
    v_start_lng := COALESCE(v_report.rescuer_start_lng, p_fallback_start_lng);

    IF v_start_lat IS NOT NULL AND v_start_lng IS NOT NULL AND p_cancel_lat IS NOT NULL AND p_cancel_lng IS NOT NULL THEN
        v_moved_meters := public.ST_Distance(
            public.ST_SetSRID(public.ST_MakePoint(v_start_lng, v_start_lat), 4326)::public.geography,
            public.ST_SetSRID(public.ST_MakePoint(p_cancel_lng, p_cancel_lat), 4326)::public.geography
        );
    END IF;

    IF v_moved_meters >= v_threshold THEN
        v_is_en_route := true;
        v_penalty_points := LEAST(-1, v_cfg_penalty);
        v_action_type := 'TRUST_SCORE_DEDUCTION';
        v_penalty_reason := format(
            'Hệ thống tự động phạt: Hủy ca cứu hộ giữa đường sau khi đã di chuyển %s m (ngưỡng %s m).%s',
            round(v_moved_meters::numeric, 0)::text,
            round(v_threshold::numeric, 0)::text,
            CASE WHEN p_reason IS NOT NULL AND length(trim(p_reason)) > 0 THEN ' Lý do user: ' || trim(p_reason) ELSE '' END
        );
    ELSE
        v_is_en_route := false;
        v_penalty_points := 0;
        v_action_type := 'WARNING';
        v_penalty_reason := format(
            'Hủy ca cứu hộ tại vị trí xuất phát (di chuyển %s m < %s m) - không trừ điểm.%s',
            round(v_moved_meters::numeric, 0)::text,
            round(v_threshold::numeric, 0)::text,
            CASE WHEN p_reason IS NOT NULL AND length(trim(p_reason)) > 0 THEN ' Lý do user: ' || trim(p_reason) ELSE '' END
        );
    END IF;

    UPDATE public.animal_reports
    SET status = 'OPEN',
        rescuer_id = NULL,
        claimed_at = NULL,
        rescuer_start_lat = NULL,
        rescuer_start_lng = NULL,
        rescue_note = v_penalty_reason
    WHERE id = p_report_id;

    INSERT INTO public.user_penalties (user_id, admin_id, related_report_id, action_type, points_delta, reason)
    VALUES (v_user_id, NULL, p_report_id, v_action_type, v_penalty_points, v_penalty_reason);

    IF v_penalty_points < 0 THEN
        UPDATE public.users
        SET trust_score = GREATEST(0, trust_score + v_penalty_points),
            role = CASE
                WHEN (trust_score + v_penalty_points) < v_min_score AND role = 'rescuer' THEN 'reporter'::public.user_role
                ELSE role
            END,
            account_status = CASE
                WHEN (trust_score + v_penalty_points) <= 0 THEN 'banned'::public.account_status_enum
                ELSE account_status
            END
        WHERE id = v_user_id
        RETURNING trust_score INTO v_new_score;

        INSERT INTO public.notifications (user_id, report_id, title, body, type)
        VALUES (
            v_user_id,
            p_report_id,
            'Phạt tự động: Hủy cứu hộ giữa đường ⚠️',
            format('Bạn bị trừ %s điểm tín nhiệm vì hủy ca sau khi đã di chuyển %s m. Điểm hiện tại: %s.',
                abs(v_penalty_points), round(v_moved_meters::numeric, 0)::text, v_new_score),
            'PENALTY'
        );
    ELSE
        SELECT trust_score INTO v_new_score FROM public.users WHERE id = v_user_id;
    END IF;

    IF v_report.reporter_id IS NOT NULL THEN
        INSERT INTO public.notifications (user_id, report_id, title, body, type)
        VALUES (
            v_report.reporter_id,
            p_report_id,
            'Ca SOS đã mở lại trên Radar 🔄',
            'Hiệp sĩ trước đó đã hủy nhiệm vụ với bé ' || v_report.animal_type || '. Hệ thống đang tìm Hiệp sĩ khác gần nhất!',
            'RESCUE'
        );
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'is_en_route', v_is_en_route,
        'moved_meters', round(v_moved_meters::numeric, 1),
        'penalty_points', v_penalty_points,
        'new_trust_score', v_new_score,
        'message', CASE
            WHEN v_is_en_route THEN format('Đã hủy ca giữa đường (di chuyển %s m). Hệ thống tự động trừ %s điểm tín nhiệm!', round(v_moved_meters::numeric, 0)::text, abs(v_penalty_points))
            ELSE format('Đã hủy ca tại vị trí xuất phát (di chuyển %s m < %s m). Không bị trừ điểm.', round(v_moved_meters::numeric, 0)::text, round(v_threshold::numeric, 0)::text)
        END
    );
END;
$$;

GRANT EXECUTE ON FUNCTION public.cancel_rescue_mission(uuid, double precision, double precision, double precision, double precision, text) TO authenticated;

-- Xóa bản overload 4 tham số cũ để chống bỏ qua ràng buộc bán kính 30m
DROP FUNCTION IF EXISTS public.complete_rescue_mission(uuid, text, text, text);

CREATE OR REPLACE FUNCTION public.complete_rescue_mission(
    p_report_id uuid,
    p_image_url text,
    p_result text,
    p_note text,
    p_rescuer_lat double precision DEFAULT NULL,
    p_rescuer_lng double precision DEFAULT NULL
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    row_count int;
    v_is_admin boolean := public.is_admin();
    v_max_dist integer := GREATEST(10, public.get_setting_int('complete_mission_max_distance_meters', 30));
    v_target_rescuer uuid;
    v_rescuer_id uuid;
    v_exact_geog public.geography;
    v_rescuer_geog public.geography;
    v_distance_meters double precision;
    v_final_status public.report_status;
    v_old_score integer;
    v_new_score integer;
    v_delta integer;
BEGIN
    -- 1. Khóa dòng ca cứu hộ để xác minh quyền & trạng thái trước khi kiểm tra tọa độ
    SELECT rescuer_id
    INTO v_target_rescuer
    FROM public.animal_reports
    WHERE id = p_report_id
      AND status = 'IN_PROGRESS'
      AND (rescuer_id = auth.uid() OR v_is_admin)
    FOR UPDATE;

    IF NOT FOUND THEN
        RETURN FALSE;
    END IF;

    -- 2. Ràng buộc cứng trên CSDL: Hiệp sĩ (không phải Admin) bắt buộc phải ở trong bán kính <= 30m quanh vị trí gốc
    IF NOT v_is_admin THEN
        IF p_rescuer_lat IS NULL OR p_rescuer_lng IS NULL
           OR p_rescuer_lat < -90 OR p_rescuer_lat > 90
           OR p_rescuer_lng < -180 OR p_rescuer_lng > 180 THEN
            RAISE EXCEPTION 'Location Required: Không xác định được vị trí GPS hiện tại của bạn. Vui lòng bật GPS và đứng trong bán kính %s m quanh vị trí thú cưng để xác nhận đã đến nơi.', v_max_dist;
        END IF;

        SELECT COALESCE(
            s.exact_location::public.geography,
            CASE
                WHEN s.exact_lat IS NOT NULL AND s.exact_lng IS NOT NULL
                THEN public.ST_SetSRID(public.ST_MakePoint(s.exact_lng, s.exact_lat), 4326)::public.geography
                ELSE NULL
            END
        )
        INTO v_exact_geog
        FROM public.report_locations_secure s
        WHERE s.report_id = p_report_id;

        IF v_exact_geog IS NULL THEN
            SELECT r.noise_location::public.geography
            INTO v_exact_geog
            FROM public.animal_reports r
            WHERE r.id = p_report_id;
        END IF;

        IF v_exact_geog IS NOT NULL THEN
            v_rescuer_geog := public.ST_SetSRID(public.ST_MakePoint(p_rescuer_lng, p_rescuer_lat), 4326)::public.geography;
            v_distance_meters := public.ST_Distance(v_exact_geog, v_rescuer_geog);

            IF v_distance_meters > v_max_dist THEN
                RAISE EXCEPTION 'Too Far From Scene: Bạn đang cách vị trí ca cứu hộ %s m (vượt quá giới hạn %s m). Hãy di chuyển đến sát hiện trường trước khi xác nhận đã đến nơi!',
                    round(v_distance_meters::numeric, 1), v_max_dist;
            END IF;
        END IF;
    END IF;

    v_final_status := CASE
        WHEN lower(COALESCE(p_result, '')) LIKE '%bỏ chạy%'
          OR lower(COALESCE(p_result, '')) LIKE '%mất dấu%'
        THEN 'LOST'::public.report_status
        ELSE 'RESOLVED'::public.report_status
    END;

    UPDATE public.animal_reports
    SET status = v_final_status,
        rescue_image_url = p_image_url,
        rescue_result = p_result,
        rescue_note = p_note,
        resolved_at = timezone('utc'::text, now()),
        rescuer_start_lat = NULL,
        rescuer_start_lng = NULL,
        description = description || E'\n\n[KẾT QUẢ CỨU HỘ]: ' || p_result || ' - ' || COALESCE(p_note, '') || E'\n[ẢNH MINH CHỨNG]: ' || p_image_url
    WHERE id = p_report_id
      AND status = 'IN_PROGRESS'
      AND (rescuer_id = auth.uid() OR v_is_admin);

    GET DIAGNOSTICS row_count = ROW_COUNT;

    IF row_count > 0 THEN
        -- Chỉ cộng +10 điểm, ghi log user_penalties & mở hồ sơ theo dõi 4 tuần khi kết quả là Thành công
        IF p_result = 'Thành công' THEN
            v_rescuer_id := COALESCE(v_target_rescuer, auth.uid());

            SELECT COALESCE(trust_score, 50)
            INTO v_old_score
            FROM public.users
            WHERE id = v_rescuer_id
            FOR UPDATE;

            v_new_score := LEAST(200, v_old_score + 10);
            v_delta := v_new_score - v_old_score;

            UPDATE public.users
            SET trust_score = v_new_score
            WHERE id = v_rescuer_id;

            INSERT INTO public.user_penalties (
                user_id, admin_id, related_report_id, action_type, points_delta, reason
            )
            VALUES (
                v_rescuer_id,
                NULL,
                p_report_id,
                'TRUST_SCORE_BONUS',
                v_delta,
                CASE
                    WHEN v_delta > 0 THEN 'Hệ thống tự động thưởng: Hoàn thành ca cứu hộ thành công.'
                    ELSE 'Hoàn thành ca cứu hộ thành công (điểm tín nhiệm đã đạt trần tối đa 200).'
                END
            );

            INSERT INTO public.adoption_tracking (report_id, adopter_id, tracking_status, current_week, next_due_date)
            VALUES (p_report_id, v_rescuer_id, 'IN_PROGRESS', 1, timezone('utc'::text, now()) + interval '7 days');
        END IF;

        RETURN TRUE;
    END IF;

    RETURN FALSE;
END;
$$;

GRANT EXECUTE ON FUNCTION public.complete_rescue_mission(uuid, text, text, text, double precision, double precision) TO authenticated;

-- ============================================================================
-- PHẦN 7: LỖI 7 & TỰ ĐỘNG PHẠT TRỄ HẠN NHẬN NUÔI 4 TUẦN (SERVER CLOCK)
-- ============================================================================

CREATE OR REPLACE FUNCTION public.sync_adoption_overdue_penalties(
    p_is_demo_mode boolean DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_caller_id uuid := auth.uid();
    v_is_admin boolean := public.is_admin();
    v_now timestamptz := timezone('utc'::text, now());
    -- OBS-02: Luôn ưu tiên đọc trực tiếp system_settings.demo_mode_enabled trên Server (chống Client giả mạo cờ)
    v_is_demo_mode boolean := public.get_setting_bool('demo_mode_enabled', COALESCE(p_is_demo_mode, true));
    v_stage_interval interval := CASE WHEN v_is_demo_mode THEN interval '2 minutes' ELSE interval '7 days' END;
    v_stage_seconds double precision := extract(epoch from v_stage_interval);
    v_overdue_penalty integer := LEAST(-1, public.get_setting_int('adoption_overdue_penalty_points', -10));
    v_min_score integer := public.get_setting_int('min_trust_score_to_rescue', 30);
    v_rec record;
    v_elapsed_sec double precision;
    v_server_week integer;
    v_w integer;
    v_img text;
    v_missed integer[];
    v_last_pen_week integer;
    v_pen_count integer;
    v_all_four boolean;
    v_new_status public.tracking_status;
    v_newly_penalized integer := 0;
    v_total_deducted integer := 0;
    v_new_score integer;
BEGIN
    IF v_caller_id IS NULL THEN
        RETURN jsonb_build_object('server_now', v_now, 'newly_penalized_weeks', 0, 'total_deducted_points', 0);
    END IF;

    FOR v_rec IN
        SELECT *
        FROM public.adoption_tracking
        WHERE tracking_status IN ('IN_PROGRESS', 'OVERDUE')
          AND (v_is_admin OR adopter_id = v_caller_id)
        FOR UPDATE
    LOOP
        v_elapsed_sec := GREATEST(0, extract(epoch from (v_now - v_rec.created_at)));
        v_server_week := floor(v_elapsed_sec / v_stage_seconds)::integer + 1;

        v_missed := '{}'::integer[];
        v_last_pen_week := COALESCE(v_rec.last_penalty_week, 0);
        v_pen_count := COALESCE(v_rec.overdue_penalty_count, 0);

        FOR v_w IN 1..LEAST(4, v_server_week - 1) LOOP
            v_img := CASE v_w
                WHEN 1 THEN v_rec.week_1_image
                WHEN 2 THEN v_rec.week_2_image
                WHEN 3 THEN v_rec.week_3_image
                WHEN 4 THEN v_rec.week_4_image
                ELSE NULL
            END;

            IF v_img IS NULL OR length(trim(v_img)) = 0 THEN
                v_missed := array_append(v_missed, v_w);

                IF v_w > v_last_pen_week AND v_rec.adopter_id IS NOT NULL THEN
                    v_last_pen_week := v_w;
                    v_pen_count := v_pen_count + 1;
                    v_newly_penalized := v_newly_penalized + 1;
                    v_total_deducted := v_total_deducted + abs(v_overdue_penalty);

                    UPDATE public.users
                    SET trust_score = GREATEST(0, trust_score + v_overdue_penalty),
                        role = CASE
                            WHEN (trust_score + v_overdue_penalty) < v_min_score AND role = 'rescuer' THEN 'reporter'::public.user_role
                            ELSE role
                        END,
                        account_status = CASE
                            WHEN (trust_score + v_overdue_penalty) <= 0 THEN 'banned'::public.account_status_enum
                            ELSE account_status
                        END
                    WHERE id = v_rec.adopter_id
                    RETURNING trust_score INTO v_new_score;

                    INSERT INTO public.user_penalties (user_id, admin_id, related_report_id, action_type, points_delta, reason)
                    VALUES (
                        v_rec.adopter_id,
                        NULL,
                        v_rec.report_id,
                        'TRUST_SCORE_DEDUCTION',
                        v_overdue_penalty,
                        format('Hệ thống tự động phạt: Trễ hạn nộp ảnh hậu kiểm nhận nuôi Tuần %s.', v_w)
                    );

                    INSERT INTO public.notifications (user_id, report_id, title, body, type)
                    VALUES (
                        v_rec.adopter_id,
                        v_rec.report_id,
                        format('Trễ hạn nộp ảnh Tuần %s (%s điểm) ⚠️', v_w, v_overdue_penalty),
                        format('Bạn đã bỏ lỡ hạn nộp ảnh xác nhận nhận nuôi Tuần %s và bị trừ %s điểm tín nhiệm. Điểm còn lại: %s.',
                            v_w, abs(v_overdue_penalty), COALESCE(v_new_score, 0)),
                        'PENALTY'
                    );
                END IF;
            END IF;
        END LOOP;

        v_all_four := (
            v_rec.week_1_image IS NOT NULL AND length(trim(v_rec.week_1_image)) > 0 AND
            v_rec.week_2_image IS NOT NULL AND length(trim(v_rec.week_2_image)) > 0 AND
            v_rec.week_3_image IS NOT NULL AND length(trim(v_rec.week_3_image)) > 0 AND
            v_rec.week_4_image IS NOT NULL AND length(trim(v_rec.week_4_image)) > 0
        );

        IF v_all_four THEN
            v_new_status := 'COMPLETED';
        ELSIF v_server_week > 4 THEN
            v_new_status := 'FAILED';
        ELSIF COALESCE(array_length(v_missed, 1), 0) > 0 THEN
            v_new_status := 'OVERDUE';
        ELSE
            v_new_status := 'IN_PROGRESS';
        END IF;

        UPDATE public.adoption_tracking
        SET current_week = LEAST(4, v_server_week),
            next_due_date = v_rec.created_at + (LEAST(4, v_server_week) * v_stage_interval),
            is_overdue = (COALESCE(array_length(v_missed, 1), 0) > 0 OR v_new_status IN ('OVERDUE', 'FAILED')),
            tracking_status = v_new_status,
            missed_weeks = v_missed,
            overdue_penalty_count = v_pen_count,
            last_penalty_week = v_last_pen_week
        WHERE id = v_rec.id;
    END LOOP;

    RETURN jsonb_build_object(
        'server_now', v_now,
        'demo_mode_enabled', v_is_demo_mode,
        'newly_penalized_weeks', v_newly_penalized,
        'total_deducted_points', v_total_deducted
    );
END;
$$;

GRANT EXECUTE ON FUNCTION public.sync_adoption_overdue_penalties(boolean) TO authenticated;

CREATE OR REPLACE FUNCTION public.submit_adoption_weekly_photo(
    p_tracking_id uuid,
    p_image_url text,
    p_is_demo_mode boolean DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id uuid := auth.uid();
    v_now timestamptz := timezone('utc'::text, now());
    -- OBS-02: Luôn ưu tiên đọc trực tiếp system_settings.demo_mode_enabled trên Server
    v_is_demo_mode boolean := public.get_setting_bool('demo_mode_enabled', COALESCE(p_is_demo_mode, true));
    v_stage_interval interval := CASE WHEN v_is_demo_mode THEN interval '2 minutes' ELSE interval '7 days' END;
    v_stage_seconds double precision := extract(epoch from v_stage_interval);
    v_rec record;
    v_elapsed_sec double precision;
    v_server_week integer;
    v_w1 text;
    v_w2 text;
    v_w3 text;
    v_w4 text;
    v_all_four boolean;
    v_new_status public.tracking_status;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Unauthorized: Vui lòng đăng nhập.';
    END IF;

    PERFORM public.sync_adoption_overdue_penalties(v_is_demo_mode);

    SELECT * INTO v_rec
    FROM public.adoption_tracking
    WHERE id = p_tracking_id AND adopter_id = v_user_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Not Found: Không tìm thấy hồ sơ nhận nuôi thuộc về bạn.';
    END IF;

    IF v_rec.tracking_status = 'COMPLETED' THEN
        RAISE EXCEPTION 'Completed: Hồ sơ nhận nuôi này đã hoàn tất 4/4 tuần.';
    END IF;

    IF v_rec.tracking_status = 'FAILED' THEN
        RAISE EXCEPTION 'Expired: Hồ sơ nhận nuôi đã hết hạn 4 tuần và bị đánh dấu KHÔNG ĐẠT (FAILED). Vui lòng liên hệ Admin.';
    END IF;

    v_elapsed_sec := GREATEST(0, extract(epoch from (v_now - v_rec.created_at)));
    v_server_week := floor(v_elapsed_sec / v_stage_seconds)::integer + 1;

    IF v_server_week > 4 THEN
        UPDATE public.adoption_tracking SET tracking_status = 'FAILED', is_overdue = true WHERE id = p_tracking_id;
        RAISE EXCEPTION 'Expired: Đã quá thời hạn theo dõi 4 tuần, không thể nộp bổ sung.';
    END IF;

    v_w1 := v_rec.week_1_image;
    v_w2 := v_rec.week_2_image;
    v_w3 := v_rec.week_3_image;
    v_w4 := v_rec.week_4_image;

    IF v_server_week = 1 THEN
        IF v_w1 IS NOT NULL THEN RAISE EXCEPTION 'Already Submitted: Bạn đã nộp ảnh Tuần 1 rồi.'; END IF;
        v_w1 := p_image_url;
    ELSIF v_server_week = 2 THEN
        IF v_w2 IS NOT NULL THEN RAISE EXCEPTION 'Already Submitted: Bạn đã nộp ảnh Tuần 2 rồi.'; END IF;
        v_w2 := p_image_url;
    ELSIF v_server_week = 3 THEN
        IF v_w3 IS NOT NULL THEN RAISE EXCEPTION 'Already Submitted: Bạn đã nộp ảnh Tuần 3 rồi.'; END IF;
        v_w3 := p_image_url;
    ELSIF v_server_week = 4 THEN
        IF v_w4 IS NOT NULL THEN RAISE EXCEPTION 'Already Submitted: Bạn đã nộp ảnh Tuần 4 rồi.'; END IF;
        v_w4 := p_image_url;
    END IF;

    v_all_four := (
        v_w1 IS NOT NULL AND length(trim(v_w1)) > 0 AND
        v_w2 IS NOT NULL AND length(trim(v_w2)) > 0 AND
        v_w3 IS NOT NULL AND length(trim(v_w3)) > 0 AND
        v_w4 IS NOT NULL AND length(trim(v_w4)) > 0
    );

    IF v_all_four THEN
        v_new_status := 'COMPLETED';
    ELSIF COALESCE(array_length(v_rec.missed_weeks, 1), 0) > 0 THEN
        v_new_status := 'OVERDUE';
    ELSE
        v_new_status := 'IN_PROGRESS';
    END IF;

    UPDATE public.adoption_tracking
    SET week_1_image = v_w1,
        week_2_image = v_w2,
        week_3_image = v_w3,
        week_4_image = v_w4,
        current_week = v_server_week,
        next_due_date = v_rec.created_at + (v_server_week * v_stage_interval),
        tracking_status = v_new_status,
        is_overdue = (v_new_status = 'OVERDUE')
    WHERE id = p_tracking_id;

    RETURN jsonb_build_object(
        'success', true,
        'submitted_week', v_server_week,
        'tracking_status', v_new_status::text,
        'all_weeks_completed', v_all_four,
        'message', CASE
            WHEN v_all_four THEN 'Chúc mừng! Bạn đã nộp đủ 4/4 tuần và hoàn thành theo dõi nhận nuôi.'
            WHEN v_server_week = 4 AND NOT v_all_four THEN 'Đã nộp ảnh Tuần 4, nhưng do thiếu tuần trước nên hồ sơ ở trạng thái TRỄ HẠN chờ Admin hậu kiểm!'
            ELSE format('Tuyệt vời! Đã nộp ảnh Tuần %s thành công (theo giờ Server).', v_server_week)
        END
    );
END;
$$;

GRANT EXECUTE ON FUNCTION public.submit_adoption_weekly_photo(uuid, text, boolean) TO authenticated;

-- ============================================================================
-- PHẦN 8: TOÀN BỘ RPC ĐIỀU HÀNH HỆ THỐNG CỦA ADMIN PORTAL (ĐỀU GHI AUDIT LOG)
-- ============================================================================

-- 8.1 Cập nhật admin_apply_penalty: xóa suspended_until khi RESTORE_ACCOUNT
CREATE OR REPLACE FUNCTION public.admin_apply_penalty(
    p_user_id uuid,
    p_action_type text,
    p_points_delta integer,
    p_reason text,
    p_related_report_id uuid DEFAULT NULL,
    p_suspend_days integer DEFAULT NULL
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_new_score integer;
    v_expires_at timestamptz;
    v_min_score integer := public.get_setting_int('min_trust_score_to_rescue', 30);
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Forbidden: Chỉ Admin mới có quyền áp dụng chế tài.';
    END IF;

    IF p_suspend_days IS NOT NULL AND p_suspend_days > 0 THEN
        v_expires_at := timezone('utc'::text, now()) + (p_suspend_days || ' days')::interval;
    END IF;

    INSERT INTO public.user_penalties (user_id, admin_id, related_report_id, action_type, points_delta, reason, expires_at)
    VALUES (p_user_id, auth.uid(), p_related_report_id, p_action_type, p_points_delta, p_reason, v_expires_at);

    UPDATE public.users
    SET trust_score = LEAST(200, GREATEST(0, trust_score + p_points_delta)),
        account_status = CASE
            WHEN p_action_type = 'BAN_PERMANENT' OR (trust_score + p_points_delta) <= 0 THEN 'banned'::public.account_status_enum
            WHEN p_action_type = 'SUSPEND_TEMP' THEN 'suspended'::public.account_status_enum
            WHEN p_action_type = 'RESTORE_ACCOUNT' THEN 'active'::public.account_status_enum
            ELSE account_status
        END,
        role = CASE
            WHEN p_action_type = 'REVOKE_RESCUER' OR ((trust_score + p_points_delta) < v_min_score AND role = 'rescuer') THEN 'reporter'::public.user_role
            ELSE role
        END,
        is_kyc_verified = CASE
            WHEN p_action_type = 'REVOKE_RESCUER' THEN false
            ELSE is_kyc_verified
        END,
        kyc_status = CASE
            WHEN p_action_type = 'REVOKE_RESCUER' THEN 'unverified'::public.kyc_status_enum
            ELSE kyc_status
        END,
        suspended_until = CASE
            WHEN p_action_type = 'RESTORE_ACCOUNT' THEN NULL
            ELSE COALESCE(v_expires_at, suspended_until)
        END
    WHERE id = p_user_id
    RETURNING trust_score INTO v_new_score;

    INSERT INTO public.admin_audit_logs (admin_id, action, target_table, target_id, reason, new_data)
    VALUES (
        auth.uid(),
        'APPLY_PENALTY_' || p_action_type,
        'users',
        p_user_id,
        p_reason,
        jsonb_build_object('points_delta', p_points_delta, 'new_trust_score', v_new_score)
    );

    INSERT INTO public.notifications (user_id, report_id, title, body, type)
    VALUES (
        p_user_id,
        p_related_report_id,
        'Thông báo Chế tài Tài khoản ⚠️',
        'Hành động: ' || p_action_type || ' (' || p_points_delta || ' điểm). Lý do: ' || p_reason,
        'PENALTY'
    );

    RETURN true;
END;
$$;

-- 8.2 Admin cập nhật trạng thái báo cáo SOS + Audit Log
CREATE OR REPLACE FUNCTION public.admin_update_report_status(
    p_report_id uuid,
    p_new_status text,
    p_reason text DEFAULT NULL
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_old_status public.report_status;
    v_target_status public.report_status;
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Forbidden: Chỉ Admin mới có quyền cưỡng chế trạng thái SOS.';
    END IF;

    v_target_status := p_new_status::public.report_status;

    SELECT status INTO v_old_status FROM public.animal_reports WHERE id = p_report_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Not Found: Không tìm thấy ca SOS.';
    END IF;

    UPDATE public.animal_reports
    SET status = v_target_status,
        rescuer_id = CASE WHEN v_target_status = 'OPEN'::public.report_status THEN NULL ELSE rescuer_id END,
        rescuer_start_lat = CASE WHEN v_target_status = 'OPEN'::public.report_status THEN NULL ELSE rescuer_start_lat END,
        rescuer_start_lng = CASE WHEN v_target_status = 'OPEN'::public.report_status THEN NULL ELSE rescuer_start_lng END,
        rescue_note = '[ADMIN]: ' || COALESCE(NULLIF(trim(p_reason), ''), 'Cập nhật trạng thái')
    WHERE id = p_report_id;

    INSERT INTO public.admin_audit_logs (admin_id, action, target_table, target_id, reason, old_data, new_data)
    VALUES (
        auth.uid(),
        'UPDATE_REPORT_STATUS',
        'animal_reports',
        p_report_id,
        p_reason,
        jsonb_build_object('status', v_old_status),
        jsonb_build_object('status', v_target_status)
    );

    RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_update_report_status(uuid, text, text) TO authenticated;

-- 8.3 Admin xóa ca SOS Spam / Vi phạm + lưu bản sao vào Audit Log
CREATE OR REPLACE FUNCTION public.admin_delete_report(
    p_report_id uuid,
    p_reason text
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_report record;
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Forbidden: Chỉ Admin mới có quyền xóa ca SOS vi phạm.';
    END IF;

    IF p_reason IS NULL OR length(trim(p_reason)) < 5 THEN
        RAISE EXCEPTION 'Audit Requirement: Bắt buộc nhập lý do tối thiểu 5 ký tự để xóa ca SOS.';
    END IF;

    SELECT id, reporter_id, animal_type, status, description
    INTO v_report
    FROM public.animal_reports
    WHERE id = p_report_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Not Found: Ca SOS không tồn tại.';
    END IF;

    INSERT INTO public.admin_audit_logs (admin_id, action, target_table, target_id, reason, old_data)
    VALUES (
        auth.uid(),
        'DELETE_REPORT_ADMIN',
        'animal_reports',
        p_report_id,
        trim(p_reason),
        jsonb_build_object(
            'reporter_id', v_report.reporter_id,
            'animal_type', v_report.animal_type,
            'status', v_report.status,
            'description', v_report.description
        )
    );

    DELETE FROM public.animal_reports WHERE id = p_report_id;
    RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_delete_report(uuid, text) TO authenticated;

-- 8.4 Admin xử lý Khiếu nại (report_disputes) + tùy chọn đánh dấu FAKE_REPORT + Audit Log
CREATE OR REPLACE FUNCTION public.admin_resolve_dispute(
    p_dispute_id uuid,
    p_decision text,
    p_resolution_note text,
    p_mark_report_fake boolean DEFAULT false
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_dispute record;
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Forbidden: Chỉ Admin mới có quyền giải quyết khiếu nại.';
    END IF;

    IF p_decision NOT IN ('CONFIRMED_VIOLATION', 'DISMISSED') THEN
        RAISE EXCEPTION 'Invalid Decision: Quyết định phải là CONFIRMED_VIOLATION hoặc DISMISSED.';
    END IF;

    UPDATE public.report_disputes
    SET status = p_decision,
        resolved_by = auth.uid(),
        resolution_note = trim(p_resolution_note),
        resolved_at = timezone('utc'::text, now())
    WHERE id = p_dispute_id
    RETURNING * INTO v_dispute;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Not Found: Không tìm thấy khiếu nại.';
    END IF;

    IF p_decision = 'CONFIRMED_VIOLATION' AND p_mark_report_fake AND v_dispute.report_id IS NOT NULL THEN
        UPDATE public.animal_reports
        SET status = 'FAKE_REPORT'::public.report_status,
            rescue_note = '[ADMIN DISPUTE]: ' || trim(p_resolution_note)
        WHERE id = v_dispute.report_id;
    END IF;

    INSERT INTO public.admin_audit_logs (admin_id, action, target_table, target_id, reason, new_data)
    VALUES (
        auth.uid(),
        'RESOLVE_DISPUTE_' || p_decision,
        'report_disputes',
        p_dispute_id,
        trim(p_resolution_note),
        jsonb_build_object('report_id', v_dispute.report_id, 'mark_report_fake', p_mark_report_fake)
    );

    IF v_dispute.flagged_by IS NOT NULL THEN
        INSERT INTO public.notifications (user_id, report_id, title, body, type)
        VALUES (
            v_dispute.flagged_by,
            v_dispute.report_id,
            'Kết quả xử lý Khiếu nại 📋',
            'Khiếu nại của bạn đã được Admin xử lý (' || p_decision || '): ' || trim(p_resolution_note),
            'SYSTEM'
        );
    END IF;

    RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_resolve_dispute(uuid, text, text, boolean) TO authenticated;

-- 8.5 Admin hậu kiểm Nhận nuôi 4 tuần + Audit Log + Thông báo người nhận nuôi
CREATE OR REPLACE FUNCTION public.admin_verify_adoption(
    p_tracking_id uuid,
    p_is_approved boolean,
    p_admin_note text
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tracking record;
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Forbidden: Chỉ Admin mới được quyền xác nhận hậu kiểm nhận nuôi.';
    END IF;

    UPDATE public.adoption_tracking
    SET verified_by_admin = p_is_approved,
        verified_by = auth.uid(),
        admin_note = trim(p_admin_note),
        verified_at = timezone('utc'::text, now()),
        tracking_status = CASE
            WHEN p_is_approved THEN 'COMPLETED'::public.tracking_status
            ELSE 'FAILED'::public.tracking_status
        END,
        is_overdue = NOT p_is_approved
    WHERE id = p_tracking_id
    RETURNING * INTO v_tracking;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Not Found: Không tìm thấy hồ sơ nhận nuôi.';
    END IF;

    INSERT INTO public.admin_audit_logs (admin_id, action, target_table, target_id, reason, new_data)
    VALUES (
        auth.uid(),
        CASE WHEN p_is_approved THEN 'VERIFY_ADOPTION_APPROVED' ELSE 'VERIFY_ADOPTION_FAILED' END,
        'adoption_tracking',
        p_tracking_id,
        trim(p_admin_note),
        jsonb_build_object('adopter_id', v_tracking.adopter_id, 'approved', p_is_approved)
    );

    IF v_tracking.adopter_id IS NOT NULL THEN
        INSERT INTO public.notifications (user_id, report_id, title, body, type)
        VALUES (
            v_tracking.adopter_id,
            v_tracking.report_id,
            CASE WHEN p_is_approved THEN 'Hậu kiểm Nhận nuôi Đạt ✅' ELSE 'Hậu kiểm Nhận nuôi Không Đạt ⚠️' END,
            'Ghi chú từ Quản trị viên: ' || trim(p_admin_note),
            'SYSTEM'
        );
    END IF;

    RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_verify_adoption(uuid, boolean, text) TO authenticated;

-- 8.6 Admin thay đổi vai trò người dùng (RBAC) + Audit Log
CREATE OR REPLACE FUNCTION public.admin_update_user_role(
    p_user_id uuid,
    p_new_role text,
    p_reason text
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_old_role public.user_role;
    v_target_role public.user_role;
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Forbidden: Chỉ Admin mới có quyền phân quyền người dùng.';
    END IF;

    v_target_role := p_new_role::public.user_role;

    IF p_user_id = auth.uid() AND v_target_role != 'admin'::public.user_role THEN
        RAISE EXCEPTION 'Safety Guard: Bạn không thể tự hạ quyền Quản trị viên của chính mình.';
    END IF;

    SELECT role INTO v_old_role FROM public.users WHERE id = p_user_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Not Found: Không tìm thấy người dùng.';
    END IF;

    UPDATE public.users
    SET role = v_target_role,
        is_kyc_verified = CASE WHEN v_target_role IN ('rescuer', 'admin') THEN true ELSE is_kyc_verified END,
        kyc_status = CASE WHEN v_target_role IN ('rescuer', 'admin') THEN 'verified'::public.kyc_status_enum ELSE kyc_status END
    WHERE id = p_user_id;

    INSERT INTO public.admin_audit_logs (admin_id, action, target_table, target_id, reason, old_data, new_data)
    VALUES (
        auth.uid(),
        'ADMIN_UPDATE_USER_ROLE',
        'users',
        p_user_id,
        trim(p_reason),
        jsonb_build_object('role', v_old_role),
        jsonb_build_object('role', v_target_role)
    );

    INSERT INTO public.notifications (user_id, title, body, type)
    VALUES (
        p_user_id,
        'Cập nhật Vai trò Tài khoản 🛡️',
        'Quản trị viên đã cập nhật vai trò của bạn sang: ' || upper(v_target_role::text) || '. Lý do: ' || trim(p_reason),
        'SYSTEM'
    );

    RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_update_user_role(uuid, text, text) TO authenticated;

-- 8.7 Admin phát thông báo Toàn hệ thống (Realtime Broadcast) + Audit Log
CREATE OR REPLACE FUNCTION public.admin_broadcast_notification(
    p_title text,
    p_body text,
    p_target_role text DEFAULT 'ALL'
) RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_count integer;
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Forbidden: Chỉ Admin mới có quyền phát thông báo toàn hệ thống.';
    END IF;

    INSERT INTO public.notifications (user_id, title, body, type)
    SELECT id, trim(p_title), trim(p_body), 'SYSTEM'
    FROM public.users
    WHERE account_status = 'active'::public.account_status_enum
      AND (upper(p_target_role) = 'ALL' OR role::text = lower(p_target_role));

    GET DIAGNOSTICS v_count = ROW_COUNT;

    INSERT INTO public.admin_audit_logs (admin_id, action, target_table, target_id, reason, new_data)
    VALUES (
        auth.uid(),
        'ADMIN_BROADCAST_NOTIFICATION',
        'notifications',
        auth.uid(),
        trim(p_title),
        jsonb_build_object('target_role', p_target_role, 'recipient_count', v_count, 'body', trim(p_body))
    );

    RETURN v_count;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_broadcast_notification(text, text, text) TO authenticated;

-- 8.8 Admin quản lý Mã mời Đăng ký Admin + Audit Log
CREATE OR REPLACE FUNCTION public.admin_create_invite_code(
    p_code text,
    p_max_uses integer DEFAULT 1,
    p_expires_days integer DEFAULT NULL,
    p_note text DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_id uuid;
    v_exp timestamptz;
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Forbidden: Chỉ Admin mới có quyền tạo mã mời Quản trị viên.';
    END IF;

    IF p_expires_days IS NOT NULL AND p_expires_days > 0 THEN
        v_exp := timezone('utc'::text, now()) + (p_expires_days || ' days')::interval;
    END IF;

    INSERT INTO public.admin_invite_codes (code, max_uses, is_active, note, created_by, expires_at)
    VALUES (upper(trim(p_code)), GREATEST(1, p_max_uses), true, p_note, auth.uid(), v_exp)
    RETURNING id INTO v_id;

    INSERT INTO public.admin_audit_logs (admin_id, action, target_table, target_id, reason, new_data)
    VALUES (
        auth.uid(),
        'ADMIN_CREATE_INVITE_CODE',
        'admin_invite_codes',
        v_id,
        COALESCE(p_note, 'Tạo mã mời Quản trị viên'),
        jsonb_build_object('code', upper(trim(p_code)), 'max_uses', GREATEST(1, p_max_uses), 'expires_at', v_exp)
    );

    RETURN v_id;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_create_invite_code(text, integer, integer, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_revoke_invite_code(p_code_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_code text;
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Forbidden: Chỉ Admin mới có quyền thu hồi mã mời.';
    END IF;

    UPDATE public.admin_invite_codes
    SET is_active = false
    WHERE id = p_code_id
    RETURNING code INTO v_code;

    IF NOT FOUND THEN RETURN false; END IF;

    INSERT INTO public.admin_audit_logs (admin_id, action, target_table, target_id, reason)
    VALUES (auth.uid(), 'ADMIN_REVOKE_INVITE_CODE', 'admin_invite_codes', p_code_id, 'Thu hồi mã mời: ' || v_code);

    RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_revoke_invite_code(uuid) TO authenticated;

-- 8.9 Admin cập nhật Tham số Hệ thống Động + Audit Log
CREATE OR REPLACE FUNCTION public.admin_update_system_setting(
    p_key text,
    p_value text,
    p_reason text
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_old_val text;
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Forbidden: Chỉ Admin mới có quyền chỉnh sửa tham số hệ thống.';
    END IF;

    SELECT value INTO v_old_val FROM public.system_settings WHERE key = p_key;

    INSERT INTO public.system_settings (key, value, updated_by, updated_at)
    VALUES (p_key, trim(p_value), auth.uid(), timezone('utc'::text, now()))
    ON CONFLICT (key) DO UPDATE
    SET value = EXCLUDED.value,
        updated_by = auth.uid(),
        updated_at = timezone('utc'::text, now());

    INSERT INTO public.admin_audit_logs (admin_id, action, target_table, target_id, reason, old_data, new_data)
    VALUES (
        auth.uid(),
        'ADMIN_UPDATE_SYSTEM_SETTING',
        'system_settings',
        auth.uid(),
        trim(p_reason),
        jsonb_build_object('key', p_key, 'value', v_old_val),
        jsonb_build_object('key', p_key, 'value', trim(p_value))
    );

    RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.admin_update_system_setting(text, text, text) TO authenticated;

-- ============================================================================
-- PHẦN 8B: TRIGGER TỰ ĐỘNG TẠO THÔNG BÁO ĐẨY KHI NHẮN TIN CỨU HỘ (rescue_chats)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.trg_notify_new_chat_message()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_reporter_id uuid;
    v_rescuer_id uuid;
    v_recipient_id uuid;
    v_sender_name text;
    v_preview text;
BEGIN
    SELECT reporter_id, rescuer_id
    INTO v_reporter_id, v_rescuer_id
    FROM public.animal_reports
    WHERE id = NEW.report_id;

    IF NOT FOUND THEN
        RETURN NEW;
    END IF;

    IF NEW.sender_id = v_reporter_id THEN
        v_recipient_id := v_rescuer_id;
    ELSIF NEW.sender_id = v_rescuer_id THEN
        v_recipient_id := v_reporter_id;
    ELSE
        RETURN NEW;
    END IF;

    IF v_recipient_id IS NULL OR v_recipient_id = NEW.sender_id THEN
        RETURN NEW;
    END IF;

    SELECT COALESCE(NULLIF(trim(full_name), ''), 'Đối tác cứu hộ')
    INTO v_sender_name
    FROM public.users
    WHERE id = NEW.sender_id;

    IF left(COALESCE(NEW.message, ''), 5) = '[IMG]' THEN
        v_preview := '📷 Đã gửi một hình ảnh';
    ELSIF left(COALESCE(NEW.message, ''), 5) = '[LOC]' THEN
        v_preview := '📍 Đã chia sẻ vị trí GPS';
    ELSE
        v_preview := trim(COALESCE(NEW.message, ''));
        IF length(v_preview) > 120 THEN
            v_preview := left(v_preview, 117) || '...';
        END IF;
        IF v_preview = '' THEN
            v_preview := 'Bạn có một tin nhắn mới';
        END IF;
    END IF;

    INSERT INTO public.notifications (user_id, report_id, title, body, type)
    VALUES (
        v_recipient_id,
        NEW.report_id,
        'Tin nhắn mới từ ' || COALESCE(v_sender_name, 'Đối tác cứu hộ'),
        v_preview,
        'CHAT'
    );

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_rescue_chat_message_notify ON public.rescue_chats;
CREATE TRIGGER on_rescue_chat_message_notify
    AFTER INSERT ON public.rescue_chats
    FOR EACH ROW
    EXECUTE FUNCTION public.trg_notify_new_chat_message();

-- ============================================================================
-- PHẦN 9: BẬT SUPABASE REALTIME CHO CÁC BẢNG CẦN STREAM TRÊN APP
-- ============================================================================
DO $$
DECLARE
    v_tbl text;
BEGIN
    FOREACH v_tbl IN ARRAY ARRAY['notifications', 'animal_reports', 'rescue_chats', 'kyc_requests', 'report_disputes']
    LOOP
        BEGIN
            EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', v_tbl);
        EXCEPTION WHEN duplicate_object THEN
            NULL;
        WHEN undefined_object THEN
            NULL;
        END;
    END LOOP;
END $$;
