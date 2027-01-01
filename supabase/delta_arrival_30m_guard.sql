-- ============================================================================
-- PAWS SOS - DELTA SQL: RÀNG BUỘC KHOẢNG CÁCH <= 30m KHI XÁC NHẬN ĐÃ ĐẾN NƠI
-- 1. Thêm cấu hình động complete_mission_max_distance_meters = 30 vào system_settings
-- 2. Xóa overload 4 tham số cũ & cập nhật RPC complete_rescue_mission bắt buộc
--    kiểm tra khoảng cách PostGIS ST_Distance(exact_location, rescuer_gps) <= 30m
-- ============================================================================

INSERT INTO public.system_settings (key, value, description)
VALUES (
    'complete_mission_max_distance_meters',
    '30',
    'Khoảng cách tối đa (mét) từ vị trí gốc thú cưng để Hiệp sĩ được phép xác nhận đã đến nơi'
)
ON CONFLICT (key) DO NOTHING;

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
