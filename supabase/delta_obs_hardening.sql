-- ============================================================================
-- PAWS SOS - DELTA SQL KHẮC PHỤC BACKLOG OBS-02 & OBS-06 (BẢNG 5.3)
-- Chỉ chạy đoạn tối giản này trên Supabase SQL Editor nếu DB đã chạy sẵn bản cũ.
-- (Toàn bộ nội dung này cũng đã được hợp nhất vào paws_sos_complete_update.sql)
-- ============================================================================

-- 1. OBS-06: Chuyển bucket tài liệu định danh CCCD (kyc_documents) sang Private + siết RLS theo chính chủ / Admin
INSERT INTO storage.buckets (id, name, public)
VALUES ('kyc_documents', 'kyc_documents', false)
ON CONFLICT (id) DO UPDATE SET public = false;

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

-- 2. OBS-02: Hàm đọc tham số boolean trực tiếp từ public.system_settings trên Server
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

-- 3. OBS-02: Cập nhật 2 RPC hậu nhận nuôi ưu tiên đọc system_settings.demo_mode_enabled trên Server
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
        RETURN jsonb_build_object(
            'server_now', v_now,
            'demo_mode_enabled', v_is_demo_mode,
            'newly_penalized_weeks', 0,
            'total_deducted_points', 0
        );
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
