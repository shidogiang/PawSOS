-- ============================================================================
-- PAWS SOS - FULL POSTGRESQL 17 + POSTGIS SCHEMA DDL (SCHEMA-ONLY, ZERO PII)
-- Extracted from production Supabase Cloud (vtwqngkmizyqadmcmbmo.supabase.co)
-- NOTE: All TABLE DATA (INSERT/COPY user rows, phones, GPS, chats, KYC) has
--       been completely stripped to comply with data privacy & GitHub security.
-- Contains: 5 ENUMs, 13 BASE TABLEs, 1 VIEW (radar_reports), GiST Index,
--           25+ SECURITY DEFINER RPCs, 8 Triggers, and 20+ RLS Policies.
-- ============================================================================

--
-- PostgreSQL database dump
--

-- Dumped from database version 17.12
-- Dumped by pg_dump version 17.0

-- Started on 2026-12-26 02:04:27

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- TOC entry 90 (class 2615 OID 2200)
-- Name: public; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA public;


--
-- TOC entry 4995 (class 0 OID 0)
-- Dependencies: 90
-- Name: SCHEMA public; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON SCHEMA public IS 'standard public schema';


--
-- TOC entry 2053 (class 1247 OID 41992)
-- Name: account_status_enum; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.account_status_enum AS ENUM (
    'active',
    'suspended',
    'banned'
);


--
-- TOC entry 2050 (class 1247 OID 41982)
-- Name: kyc_status_enum; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.kyc_status_enum AS ENUM (
    'unverified',
    'pending',
    'verified',
    'rejected'
);


--
-- TOC entry 2008 (class 1247 OID 18523)
-- Name: report_status; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.report_status AS ENUM (
    'OPEN',
    'IN_PROGRESS',
    'RESOLVED',
    'CANCELLED',
    'FAKE_REPORT',
    'LOST',
    'PENDING_REVIEW'
);


--
-- TOC entry 2011 (class 1247 OID 18534)
-- Name: tracking_status; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.tracking_status AS ENUM (
    'IN_PROGRESS',
    'COMPLETED',
    'FAILED',
    'OVERDUE'
);


--
-- TOC entry 2047 (class 1247 OID 41972)
-- Name: user_role; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.user_role AS ENUM (
    'guest',
    'reporter',
    'rescuer',
    'admin'
);


--
-- TOC entry 1247 (class 1255 OID 50125)
-- Name: accept_rescue_mission(uuid, double precision, double precision); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.accept_rescue_mission(p_report_id uuid, p_start_lat double precision DEFAULT NULL::double precision, p_start_lng double precision DEFAULT NULL::double precision) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1238 (class 1255 OID 42143)
-- Name: admin_apply_penalty(uuid, text, integer, text, uuid, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_apply_penalty(p_user_id uuid, p_action_type text, p_points_delta integer, p_reason text, p_related_report_id uuid DEFAULT NULL::uuid, p_suspend_days integer DEFAULT NULL::integer) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1256 (class 1255 OID 50140)
-- Name: admin_broadcast_notification(text, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_broadcast_notification(p_title text, p_body text, p_target_role text DEFAULT 'ALL'::text) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1257 (class 1255 OID 50141)
-- Name: admin_create_invite_code(text, integer, integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_create_invite_code(p_code text, p_max_uses integer DEFAULT 1, p_expires_days integer DEFAULT NULL::integer, p_note text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1252 (class 1255 OID 50136)
-- Name: admin_delete_report(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_delete_report(p_report_id uuid, p_reason text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1237 (class 1255 OID 42142)
-- Name: admin_get_exact_location(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_get_exact_location(p_report_id uuid, p_reason text) RETURNS TABLE(report_id uuid, exact_lat double precision, exact_lng double precision)
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
BEGIN
    IF NOT public.is_admin() THEN
        RAISE EXCEPTION 'Forbidden: Chỉ Admin mới được quyền truy cập chức năng này.';
    END IF;

    IF p_reason IS NULL OR length(trim(p_reason)) < 5 THEN
        RAISE EXCEPTION 'Audit Requirement: Bắt buộc nhập lý do tối thiểu 5 ký tự để mở khóa tọa độ gốc.';
    END IF;

    INSERT INTO public.admin_audit_logs (admin_id, action, target_table, target_id, reason)
    VALUES (auth.uid(), 'VIEW_EXACT_LOCATION', 'report_locations_secure', p_report_id, p_reason);

    RETURN QUERY
    SELECT r.report_id, r.exact_lat, r.exact_lng
    FROM public.report_locations_secure r
    WHERE r.report_id = p_report_id;
END;
$$;


--
-- TOC entry 1253 (class 1255 OID 50137)
-- Name: admin_resolve_dispute(uuid, text, text, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_resolve_dispute(p_dispute_id uuid, p_decision text, p_resolution_note text, p_mark_report_fake boolean DEFAULT false) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1236 (class 1255 OID 42141)
-- Name: admin_review_kyc(uuid, public.kyc_status_enum, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_review_kyc(p_request_id uuid, p_decision public.kyc_status_enum, p_rejection_reason text DEFAULT NULL::text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1258 (class 1255 OID 50142)
-- Name: admin_revoke_invite_code(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_revoke_invite_code(p_code_id uuid) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1251 (class 1255 OID 50135)
-- Name: admin_update_report_status(uuid, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_update_report_status(p_report_id uuid, p_new_status text, p_reason text DEFAULT NULL::text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1259 (class 1255 OID 50143)
-- Name: admin_update_system_setting(text, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_update_system_setting(p_key text, p_value text, p_reason text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1255 (class 1255 OID 50139)
-- Name: admin_update_user_role(uuid, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_update_user_role(p_user_id uuid, p_new_role text, p_reason text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1254 (class 1255 OID 50138)
-- Name: admin_verify_adoption(uuid, boolean, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_verify_adoption(p_tracking_id uuid, p_is_approved boolean, p_admin_note text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1248 (class 1255 OID 50126)
-- Name: cancel_rescue_mission(uuid, double precision, double precision, double precision, double precision, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.cancel_rescue_mission(p_report_id uuid, p_cancel_lat double precision DEFAULT NULL::double precision, p_cancel_lng double precision DEFAULT NULL::double precision, p_fallback_start_lat double precision DEFAULT NULL::double precision, p_fallback_start_lng double precision DEFAULT NULL::double precision, p_reason text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1242 (class 1255 OID 50120)
-- Name: check_and_restore_suspended_user(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.check_and_restore_suspended_user() RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1244 (class 1255 OID 50122)
-- Name: claim_admin_role_with_invite(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.claim_admin_role_with_invite(p_code text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1210 (class 1255 OID 18788)
-- Name: complete_rescue_mission(uuid, text, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.complete_rescue_mission(p_report_id uuid, p_image_url text, p_result text, p_note text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
    row_count int;
    v_target_rescuer uuid;
    v_rescuer_id uuid;
    v_final_status public.report_status;
    v_old_score integer;
    v_new_score integer;
    v_delta integer;
BEGIN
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
      AND (rescuer_id = auth.uid() OR public.is_admin())
    RETURNING rescuer_id INTO v_target_rescuer;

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


--
-- TOC entry 1209 (class 1255 OID 18681)
-- Name: create_emergency_report(text, text[], text, text, double precision, double precision); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_emergency_report(p_animal_type text, p_conditions text[], p_description text, p_image_url text, p_lat double precision, p_lng double precision) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1240 (class 1255 OID 50118)
-- Name: get_server_time(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_server_time() RETURNS timestamp with time zone
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
    SELECT timezone('utc'::text, now());
$$;


--
-- TOC entry 1260 (class 1255 OID 50278)
-- Name: get_setting_bool(text, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_setting_bool(p_key text, p_default boolean) RETURNS boolean
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1241 (class 1255 OID 50119)
-- Name: get_setting_int(text, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_setting_int(p_key text, p_default integer) RETURNS integer
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1208 (class 1255 OID 18655)
-- Name: handle_new_user(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.handle_new_user() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1229 (class 1255 OID 42003)
-- Name: is_admin(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.is_admin() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1245 (class 1255 OID 50123)
-- Name: log_admin_session_event(text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.log_admin_session_event(p_action text, p_reason text DEFAULT NULL::text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1211 (class 1255 OID 18836)
-- Name: notify_reporter_on_rescue_change(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_reporter_on_rescue_change() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
BEGIN
    IF OLD.status IS DISTINCT FROM NEW.status THEN
        INSERT INTO public.report_status_history (report_id, changed_by, old_status, new_status, change_reason)
        VALUES (NEW.id, auth.uid(), OLD.status, NEW.status, COALESCE(NEW.rescue_note, 'Cập nhật trạng thái hệ thống'));

        IF NEW.status = 'IN_PROGRESS' AND OLD.status = 'OPEN' THEN
            INSERT INTO public.notifications (user_id, report_id, title, body, type)
            VALUES (NEW.reporter_id, NEW.id, 'SOS Đang Được Xử Lý 🚨',
                    'Một hiệp sĩ đang trên đường đến cứu bé ' || NEW.animal_type || ' của bạn!', 'RESCUE');
        ELSIF NEW.status = 'RESOLVED' AND OLD.status = 'IN_PROGRESS' THEN
            INSERT INTO public.notifications (user_id, report_id, title, body, type)
            VALUES (NEW.reporter_id, NEW.id, 'Cứu Hộ Thành Công 💚',
                    'Bé ' || NEW.animal_type || ' đã an toàn. Cảm ơn bạn đã báo cáo!', 'RESCUE');
        END IF;
    END IF;
    RETURN NEW;
END;
$$;


--
-- TOC entry 1250 (class 1255 OID 50132)
-- Name: submit_adoption_weekly_photo(uuid, text, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.submit_adoption_weekly_photo(p_tracking_id uuid, p_image_url text, p_is_demo_mode boolean DEFAULT NULL::boolean) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1246 (class 1255 OID 50124)
-- Name: submit_kyc_request(text, text, text, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.submit_kyc_request(p_id_card_number_hash text, p_front_id_image_url text, p_back_id_image_url text, p_selfie_image_url text, p_submitted_phone text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1249 (class 1255 OID 50129)
-- Name: sync_adoption_overdue_penalties(boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.sync_adoption_overdue_penalties(p_is_demo_mode boolean DEFAULT NULL::boolean) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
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


--
-- TOC entry 1233 (class 1255 OID 42014)
-- Name: trg_bridge_legacy_secure_locations(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.trg_bridge_legacy_secure_locations() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
BEGIN
    INSERT INTO public.report_locations_secure (report_id, exact_location, exact_lat, exact_lng, created_at)
    VALUES (
        NEW.report_id,
        public.ST_SetSRID(public.ST_MakePoint(NEW.exact_lng, NEW.exact_lat), 4326),
        NEW.exact_lat,
        NEW.exact_lng,
        COALESCE(NEW.created_at, timezone('utc'::text, now()))
    )
    ON CONFLICT (report_id) DO UPDATE
    SET exact_lat = EXCLUDED.exact_lat,
        exact_lng = EXCLUDED.exact_lng,
        exact_location = EXCLUDED.exact_location;
    RETURN NEW;
END;
$$;


--
-- TOC entry 1235 (class 1255 OID 42139)
-- Name: trg_immutable_audit_log(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.trg_immutable_audit_log() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    RAISE EXCEPTION 'Audit Trail Violation: Bảng admin_audit_logs là bất biến, cấm chỉnh sửa hoặc xóa dữ liệu!';
END;
$$;


--
-- TOC entry 1234 (class 1255 OID 42045)
-- Name: trg_protect_adoption_tracking(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.trg_protect_adoption_tracking() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF current_user IN ('authenticated', 'anon') AND NOT public.is_admin() THEN
        IF NEW.verified_by_admin IS DISTINCT FROM OLD.verified_by_admin
           OR NEW.verified_by IS DISTINCT FROM OLD.verified_by
           OR NEW.admin_note IS DISTINCT FROM OLD.admin_note
           OR NEW.verified_at IS DISTINCT FROM OLD.verified_at THEN
            RAISE EXCEPTION 'Security Violation: Chỉ Quản trị viên mới được phép xác nhận hậu kiểm nhận nuôi.';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;


--
-- TOC entry 1239 (class 1255 OID 50115)
-- Name: trg_protect_report_client_mutations(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.trg_protect_report_client_mutations() RETURNS trigger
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


--
-- TOC entry 1230 (class 1255 OID 42004)
-- Name: trg_protect_user_sensitive_fields(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.trg_protect_user_sensitive_fields() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF current_user IN ('authenticated', 'anon') AND NOT public.is_admin() THEN
        IF NEW.role IS DISTINCT FROM OLD.role
           OR NEW.trust_score IS DISTINCT FROM OLD.trust_score
           OR NEW.is_kyc_verified IS DISTINCT FROM OLD.is_kyc_verified
           OR NEW.kyc_status IS DISTINCT FROM OLD.kyc_status
           OR NEW.account_status IS DISTINCT FROM OLD.account_status
           OR NEW.suspended_until IS DISTINCT FROM OLD.suspended_until THEN
            RAISE EXCEPTION 'Security Violation: Bạn không có quyền tự thay đổi điểm tín nhiệm, vai trò hoặc trạng thái KYC.';
        END IF;
    END IF;
    NEW.updated_at := timezone('utc'::text, now());
    RETURN NEW;
END;
$$;


--
-- TOC entry 1231 (class 1255 OID 42009)
-- Name: trg_sync_animal_report_coords(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.trg_sync_animal_report_coords() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
BEGIN
    IF NEW.noise_location IS NOT NULL AND (NEW.noise_lat IS NULL OR NEW.noise_lng IS NULL) THEN
        NEW.noise_lat := public.ST_Y(NEW.noise_location::public.geometry);
        NEW.noise_lng := public.ST_X(NEW.noise_location::public.geometry);
    ELSIF NEW.noise_location IS NULL AND NEW.noise_lat IS NOT NULL AND NEW.noise_lng IS NOT NULL THEN
        NEW.noise_location := public.ST_SetSRID(public.ST_MakePoint(NEW.noise_lng, NEW.noise_lat), 4326);
    END IF;
    NEW.updated_at := timezone('utc'::text, now());
    RETURN NEW;
END;
$$;


--
-- TOC entry 1232 (class 1255 OID 42012)
-- Name: trg_sync_secure_location_coords(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.trg_sync_secure_location_coords() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
BEGIN
    IF NEW.exact_location IS NOT NULL AND (NEW.exact_lat IS NULL OR NEW.exact_lng IS NULL) THEN
        NEW.exact_lat := public.ST_Y(NEW.exact_location::public.geometry);
        NEW.exact_lng := public.ST_X(NEW.exact_location::public.geometry);
    ELSIF NEW.exact_location IS NULL AND NEW.exact_lat IS NOT NULL AND NEW.exact_lng IS NOT NULL THEN
        NEW.exact_location := public.ST_SetSRID(public.ST_MakePoint(NEW.exact_lng, NEW.exact_lat), 4326);
    END IF;
    RETURN NEW;
END;
$$;


--
-- TOC entry 1243 (class 1255 OID 50121)
-- Name: verify_admin_invite_code(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.verify_admin_invite_code(p_code text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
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


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- TOC entry 371 (class 1259 OID 42125)
-- Name: admin_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admin_audit_logs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    admin_id uuid NOT NULL,
    action text NOT NULL,
    target_table text NOT NULL,
    target_id uuid NOT NULL,
    reason text,
    old_data jsonb,
    new_data jsonb,
    created_at timestamp with time zone DEFAULT timezone('utc'::text, now()) NOT NULL
);


--
-- TOC entry 373 (class 1259 OID 50074)
-- Name: admin_invite_codes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admin_invite_codes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    code text NOT NULL,
    max_uses integer DEFAULT 1 NOT NULL,
    current_uses integer DEFAULT 0 NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    note text,
    created_by uuid,
    expires_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT timezone('utc'::text, now()) NOT NULL,
    CONSTRAINT admin_invite_codes_current_uses_check CHECK ((current_uses >= 0)),
    CONSTRAINT admin_invite_codes_max_uses_check CHECK ((max_uses > 0))
);
ALTER TABLE ONLY public.admin_invite_codes ALTER COLUMN id SET (pg_attver=14411673176);
ALTER TABLE ONLY public.admin_invite_codes ALTER COLUMN code SET (pg_attver=14411673176);
ALTER TABLE ONLY public.admin_invite_codes ALTER COLUMN max_uses SET (pg_attver=14411673176);
ALTER TABLE ONLY public.admin_invite_codes ALTER COLUMN current_uses SET (pg_attver=14411673176);
ALTER TABLE ONLY public.admin_invite_codes ALTER COLUMN is_active SET (pg_attver=14411673176);
ALTER TABLE ONLY public.admin_invite_codes ALTER COLUMN note SET (pg_attver=14411673176);
ALTER TABLE ONLY public.admin_invite_codes ALTER COLUMN created_by SET (pg_attver=14411673176);
ALTER TABLE ONLY public.admin_invite_codes ALTER COLUMN expires_at SET (pg_attver=14411673176);
ALTER TABLE ONLY public.admin_invite_codes ALTER COLUMN created_at SET (pg_attver=14411673176);


--
-- TOC entry 358 (class 1259 OID 18609)
-- Name: adoption_tracking; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.adoption_tracking (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    report_id uuid,
    adopter_id uuid,
    week_1_image text,
    week_2_image text,
    week_3_image text,
    week_4_image text,
    tracking_status public.tracking_status DEFAULT 'IN_PROGRESS'::public.tracking_status,
    created_at timestamp with time zone DEFAULT timezone('utc'::text, now()),
    current_week integer DEFAULT 1,
    next_due_date timestamp with time zone DEFAULT (timezone('utc'::text, now()) + '7 days'::interval),
    is_overdue boolean DEFAULT false,
    verified_by_admin boolean DEFAULT false,
    verified_by uuid,
    admin_note text,
    verified_at timestamp with time zone,
    overdue_penalty_count integer DEFAULT 0 NOT NULL,
    last_penalty_week integer DEFAULT 0 NOT NULL,
    missed_weeks integer[] DEFAULT '{}'::integer[] NOT NULL
);
ALTER TABLE ONLY public.adoption_tracking ALTER COLUMN overdue_penalty_count SET (pg_attver=14411636776);
ALTER TABLE ONLY public.adoption_tracking ALTER COLUMN last_penalty_week SET (pg_attver=14411647720);
ALTER TABLE ONLY public.adoption_tracking ALTER COLUMN missed_weeks SET (pg_attver=14411649864);


--
-- TOC entry 355 (class 1259 OID 18558)
-- Name: animal_reports; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.animal_reports (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    reporter_id uuid,
    rescuer_id uuid,
    animal_type text NOT NULL,
    status public.report_status DEFAULT 'OPEN'::public.report_status,
    description text,
    image_url text NOT NULL,
    noise_location public.geometry(Point,4326),
    created_at timestamp with time zone DEFAULT timezone('utc'::text, now()),
    conditions text[],
    noise_lat double precision,
    noise_lng double precision,
    is_manual_gps boolean DEFAULT false,
    rescue_image_url text,
    rescue_result text,
    rescue_note text,
    rescue_distance_meters double precision,
    claimed_at timestamp with time zone,
    resolved_at timestamp with time zone,
    updated_at timestamp with time zone DEFAULT timezone('utc'::text, now()),
    rescuer_start_lat double precision,
    rescuer_start_lng double precision
);
ALTER TABLE ONLY public.animal_reports ALTER COLUMN rescuer_start_lat SET (pg_attver=14411628632);
ALTER TABLE ONLY public.animal_reports ALTER COLUMN rescuer_start_lng SET (pg_attver=14411635952);


--
-- TOC entry 368 (class 1259 OID 42047)
-- Name: kyc_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.kyc_requests (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    id_card_number_hash text NOT NULL,
    front_id_image_url text NOT NULL,
    back_id_image_url text NOT NULL,
    selfie_image_url text NOT NULL,
    submitted_phone text NOT NULL,
    status public.kyc_status_enum DEFAULT 'pending'::public.kyc_status_enum NOT NULL,
    reviewed_by uuid,
    rejection_reason text,
    reviewed_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT timezone('utc'::text, now()) NOT NULL
);


--
-- TOC entry 359 (class 1259 OID 18818)
-- Name: notifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notifications (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    user_id uuid,
    title text NOT NULL,
    body text NOT NULL,
    type text NOT NULL,
    is_read boolean DEFAULT false,
    created_at timestamp with time zone DEFAULT now(),
    report_id uuid
);


--
-- TOC entry 367 (class 1259 OID 42016)
-- Name: radar_reports; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.radar_reports AS
 SELECT id,
    reporter_id,
    rescuer_id,
    animal_type,
    conditions,
    status,
    description,
    image_url,
    created_at,
    COALESCE(noise_lat, public.st_y((noise_location)::public.geometry)) AS noise_lat,
    COALESCE(noise_lng, public.st_x((noise_location)::public.geometry)) AS noise_lng
   FROM public.animal_reports
  WHERE (status = 'OPEN'::public.report_status);


--
-- TOC entry 369 (class 1259 OID 42067)
-- Name: report_disputes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.report_disputes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    report_id uuid NOT NULL,
    flagged_by uuid,
    accused_user_id uuid,
    dispute_type text NOT NULL,
    evidence_description text NOT NULL,
    evidence_image_url text,
    status text DEFAULT 'PENDING'::text NOT NULL,
    resolved_by uuid,
    resolution_note text,
    resolved_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT timezone('utc'::text, now()) NOT NULL,
    CONSTRAINT report_disputes_dispute_type_check CHECK ((dispute_type = ANY (ARRAY['FAKE_SOS'::text, 'GPS_MISMATCH'::text, 'ABANDONED_MISSION'::text, 'ABUSE_SUSPECTED'::text]))),
    CONSTRAINT report_disputes_status_check CHECK ((status = ANY (ARRAY['PENDING'::text, 'CONFIRMED_VIOLATION'::text, 'DISMISSED'::text])))
);


--
-- TOC entry 356 (class 1259 OID 18578)
-- Name: report_locations_secure; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.report_locations_secure (
    report_id uuid NOT NULL,
    exact_location public.geometry(Point,4326) NOT NULL,
    gps_accuracy double precision,
    exact_lat double precision,
    exact_lng double precision,
    created_at timestamp with time zone DEFAULT timezone('utc'::text, now())
);


--
-- TOC entry 357 (class 1259 OID 18590)
-- Name: report_status_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.report_status_history (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    report_id uuid,
    changed_by uuid,
    old_status public.report_status,
    new_status public.report_status,
    change_reason text,
    created_at timestamp with time zone DEFAULT timezone('utc'::text, now())
);


--
-- TOC entry 360 (class 1259 OID 18838)
-- Name: rescue_chats; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rescue_chats (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    report_id uuid NOT NULL,
    sender_id uuid,
    message text NOT NULL,
    created_at timestamp with time zone DEFAULT now()
);


--
-- TOC entry 374 (class 1259 OID 50095)
-- Name: system_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.system_settings (
    key text NOT NULL,
    value text NOT NULL,
    description text DEFAULT ''::text NOT NULL,
    updated_by uuid,
    updated_at timestamp with time zone DEFAULT timezone('utc'::text, now()) NOT NULL
);
ALTER TABLE ONLY public.system_settings ALTER COLUMN key SET (pg_attver=14411755184);
ALTER TABLE ONLY public.system_settings ALTER COLUMN value SET (pg_attver=14411755184);
ALTER TABLE ONLY public.system_settings ALTER COLUMN description SET (pg_attver=14411755184);
ALTER TABLE ONLY public.system_settings ALTER COLUMN updated_by SET (pg_attver=14411755184);
ALTER TABLE ONLY public.system_settings ALTER COLUMN updated_at SET (pg_attver=14411755184);


--
-- TOC entry 370 (class 1259 OID 42099)
-- Name: user_penalties; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_penalties (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    admin_id uuid,
    related_report_id uuid,
    action_type text NOT NULL,
    points_delta integer DEFAULT 0 NOT NULL,
    reason text NOT NULL,
    expires_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT timezone('utc'::text, now()) NOT NULL,
    CONSTRAINT user_penalties_action_type_check CHECK ((action_type = ANY (ARRAY['WARNING'::text, 'TRUST_SCORE_DEDUCTION'::text, 'TRUST_SCORE_BONUS'::text, 'REVOKE_RESCUER'::text, 'SUSPEND_TEMP'::text, 'BAN_PERMANENT'::text, 'RESTORE_ACCOUNT'::text])))
);


--
-- TOC entry 354 (class 1259 OID 18541)
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id uuid NOT NULL,
    full_name text NOT NULL,
    phone_number text NOT NULL,
    password_hash text NOT NULL,
    avatar_url text,
    trust_score integer DEFAULT 50,
    is_kyc_verified boolean DEFAULT false,
    created_at timestamp with time zone DEFAULT timezone('utc'::text, now()),
    email character varying(255),
    role public.user_role DEFAULT 'reporter'::public.user_role NOT NULL,
    kyc_status public.kyc_status_enum DEFAULT 'unverified'::public.kyc_status_enum NOT NULL,
    account_status public.account_status_enum DEFAULT 'active'::public.account_status_enum NOT NULL,
    suspended_until timestamp with time zone,
    updated_at timestamp with time zone DEFAULT timezone('utc'::text, now())
);


-- [TABLE DATA STRIPPED — ZERO PII POLICY FOR PUBLIC REPOSITORY]

--
-- TOC entry 4734 (class 2606 OID 42133)
-- Name: admin_audit_logs admin_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_audit_logs
    ADD CONSTRAINT admin_audit_logs_pkey PRIMARY KEY (id);


--
-- TOC entry 4736 (class 2606 OID 50089)
-- Name: admin_invite_codes admin_invite_codes_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_invite_codes
    ADD CONSTRAINT admin_invite_codes_code_key UNIQUE (code);


--
-- TOC entry 4738 (class 2606 OID 50087)
-- Name: admin_invite_codes admin_invite_codes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_invite_codes
    ADD CONSTRAINT admin_invite_codes_pkey PRIMARY KEY (id);


--
-- TOC entry 4722 (class 2606 OID 18618)
-- Name: adoption_tracking adoption_tracking_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.adoption_tracking
    ADD CONSTRAINT adoption_tracking_pkey PRIMARY KEY (id);


--
-- TOC entry 4715 (class 2606 OID 18567)
-- Name: animal_reports animal_reports_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.animal_reports
    ADD CONSTRAINT animal_reports_pkey PRIMARY KEY (id);


--
-- TOC entry 4728 (class 2606 OID 42056)
-- Name: kyc_requests kyc_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kyc_requests
    ADD CONSTRAINT kyc_requests_pkey PRIMARY KEY (id);


--
-- TOC entry 4724 (class 2606 OID 18827)
-- Name: notifications notifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_pkey PRIMARY KEY (id);


--
-- TOC entry 4730 (class 2606 OID 42078)
-- Name: report_disputes report_disputes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_disputes
    ADD CONSTRAINT report_disputes_pkey PRIMARY KEY (id);


--
-- TOC entry 4718 (class 2606 OID 18584)
-- Name: report_locations_secure report_locations_secure_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_locations_secure
    ADD CONSTRAINT report_locations_secure_pkey PRIMARY KEY (report_id);


--
-- TOC entry 4720 (class 2606 OID 18598)
-- Name: report_status_history report_status_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_status_history
    ADD CONSTRAINT report_status_history_pkey PRIMARY KEY (id);


--
-- TOC entry 4726 (class 2606 OID 18846)
-- Name: rescue_chats rescue_chats_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rescue_chats
    ADD CONSTRAINT rescue_chats_pkey PRIMARY KEY (id);


--
-- TOC entry 4740 (class 2606 OID 50103)
-- Name: system_settings system_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.system_settings
    ADD CONSTRAINT system_settings_pkey PRIMARY KEY (key);


--
-- TOC entry 4732 (class 2606 OID 42109)
-- Name: user_penalties user_penalties_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_penalties
    ADD CONSTRAINT user_penalties_pkey PRIMARY KEY (id);


--
-- TOC entry 4711 (class 2606 OID 18552)
-- Name: users users_phone_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_phone_number_key UNIQUE (phone_number);


--
-- TOC entry 4713 (class 2606 OID 18550)
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- TOC entry 4716 (class 1259 OID 42008)
-- Name: idx_animal_reports_noise_geog; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_animal_reports_noise_geog ON public.animal_reports USING gist (((noise_location)::public.geography));


--
-- TOC entry 4772 (class 2620 OID 42140)
-- Name: admin_audit_logs enforce_immutable_audit_log; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER enforce_immutable_audit_log BEFORE DELETE OR UPDATE ON public.admin_audit_logs FOR EACH ROW EXECUTE FUNCTION public.trg_immutable_audit_log();


--
-- TOC entry 4771 (class 2620 OID 42046)
-- Name: adoption_tracking protect_adoption_tracking; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_adoption_tracking BEFORE UPDATE ON public.adoption_tracking FOR EACH ROW EXECUTE FUNCTION public.trg_protect_adoption_tracking();


--
-- TOC entry 4767 (class 2620 OID 50157)
-- Name: animal_reports protect_report_client_mutations; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_report_client_mutations BEFORE UPDATE ON public.animal_reports FOR EACH ROW EXECUTE FUNCTION public.trg_protect_report_client_mutations();


--
-- TOC entry 4766 (class 2620 OID 42005)
-- Name: users protect_user_sensitive_fields; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER protect_user_sensitive_fields BEFORE UPDATE ON public.users FOR EACH ROW EXECUTE FUNCTION public.trg_protect_user_sensitive_fields();


--
-- TOC entry 4768 (class 2620 OID 42010)
-- Name: animal_reports sync_animal_report_coords; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER sync_animal_report_coords BEFORE INSERT OR UPDATE ON public.animal_reports FOR EACH ROW EXECUTE FUNCTION public.trg_sync_animal_report_coords();


--
-- TOC entry 4770 (class 2620 OID 42013)
-- Name: report_locations_secure sync_secure_location_coords; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER sync_secure_location_coords BEFORE INSERT OR UPDATE ON public.report_locations_secure FOR EACH ROW EXECUTE FUNCTION public.trg_sync_secure_location_coords();


--
-- TOC entry 4769 (class 2620 OID 18837)
-- Name: animal_reports trigger_notify_on_status_change; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trigger_notify_on_status_change AFTER UPDATE ON public.animal_reports FOR EACH ROW EXECUTE FUNCTION public.notify_reporter_on_rescue_change();


--
-- TOC entry 4763 (class 2606 OID 42134)
-- Name: admin_audit_logs admin_audit_logs_admin_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_audit_logs
    ADD CONSTRAINT admin_audit_logs_admin_id_fkey FOREIGN KEY (admin_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- TOC entry 4764 (class 2606 OID 50090)
-- Name: admin_invite_codes admin_invite_codes_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_invite_codes
    ADD CONSTRAINT admin_invite_codes_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 4747 (class 2606 OID 18624)
-- Name: adoption_tracking adoption_tracking_adopter_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.adoption_tracking
    ADD CONSTRAINT adoption_tracking_adopter_id_fkey FOREIGN KEY (adopter_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 4748 (class 2606 OID 18619)
-- Name: adoption_tracking adoption_tracking_report_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.adoption_tracking
    ADD CONSTRAINT adoption_tracking_report_id_fkey FOREIGN KEY (report_id) REFERENCES public.animal_reports(id) ON DELETE CASCADE;


--
-- TOC entry 4749 (class 2606 OID 42040)
-- Name: adoption_tracking adoption_tracking_verified_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.adoption_tracking
    ADD CONSTRAINT adoption_tracking_verified_by_fkey FOREIGN KEY (verified_by) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 4742 (class 2606 OID 18568)
-- Name: animal_reports animal_reports_reporter_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.animal_reports
    ADD CONSTRAINT animal_reports_reporter_id_fkey FOREIGN KEY (reporter_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 4743 (class 2606 OID 18573)
-- Name: animal_reports animal_reports_rescuer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.animal_reports
    ADD CONSTRAINT animal_reports_rescuer_id_fkey FOREIGN KEY (rescuer_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 4754 (class 2606 OID 42062)
-- Name: kyc_requests kyc_requests_reviewed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kyc_requests
    ADD CONSTRAINT kyc_requests_reviewed_by_fkey FOREIGN KEY (reviewed_by) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 4755 (class 2606 OID 42057)
-- Name: kyc_requests kyc_requests_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kyc_requests
    ADD CONSTRAINT kyc_requests_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 4750 (class 2606 OID 42031)
-- Name: notifications notifications_report_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_report_id_fkey FOREIGN KEY (report_id) REFERENCES public.animal_reports(id) ON DELETE SET NULL;


--
-- TOC entry 4751 (class 2606 OID 18828)
-- Name: notifications notifications_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- TOC entry 4756 (class 2606 OID 42089)
-- Name: report_disputes report_disputes_accused_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_disputes
    ADD CONSTRAINT report_disputes_accused_user_id_fkey FOREIGN KEY (accused_user_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 4757 (class 2606 OID 42084)
-- Name: report_disputes report_disputes_flagged_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_disputes
    ADD CONSTRAINT report_disputes_flagged_by_fkey FOREIGN KEY (flagged_by) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 4758 (class 2606 OID 42079)
-- Name: report_disputes report_disputes_report_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_disputes
    ADD CONSTRAINT report_disputes_report_id_fkey FOREIGN KEY (report_id) REFERENCES public.animal_reports(id) ON DELETE CASCADE;


--
-- TOC entry 4759 (class 2606 OID 42094)
-- Name: report_disputes report_disputes_resolved_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_disputes
    ADD CONSTRAINT report_disputes_resolved_by_fkey FOREIGN KEY (resolved_by) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 4744 (class 2606 OID 18585)
-- Name: report_locations_secure report_locations_secure_report_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_locations_secure
    ADD CONSTRAINT report_locations_secure_report_id_fkey FOREIGN KEY (report_id) REFERENCES public.animal_reports(id) ON DELETE CASCADE;


--
-- TOC entry 4745 (class 2606 OID 18604)
-- Name: report_status_history report_status_history_changed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_status_history
    ADD CONSTRAINT report_status_history_changed_by_fkey FOREIGN KEY (changed_by) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 4746 (class 2606 OID 18599)
-- Name: report_status_history report_status_history_report_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_status_history
    ADD CONSTRAINT report_status_history_report_id_fkey FOREIGN KEY (report_id) REFERENCES public.animal_reports(id) ON DELETE CASCADE;


--
-- TOC entry 4752 (class 2606 OID 42026)
-- Name: rescue_chats rescue_chats_report_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rescue_chats
    ADD CONSTRAINT rescue_chats_report_id_fkey FOREIGN KEY (report_id) REFERENCES public.animal_reports(id) ON DELETE CASCADE;


--
-- TOC entry 4753 (class 2606 OID 18847)
-- Name: rescue_chats rescue_chats_sender_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rescue_chats
    ADD CONSTRAINT rescue_chats_sender_id_fkey FOREIGN KEY (sender_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- TOC entry 4765 (class 2606 OID 50104)
-- Name: system_settings system_settings_updated_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.system_settings
    ADD CONSTRAINT system_settings_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 4760 (class 2606 OID 42115)
-- Name: user_penalties user_penalties_admin_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_penalties
    ADD CONSTRAINT user_penalties_admin_id_fkey FOREIGN KEY (admin_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 4761 (class 2606 OID 42120)
-- Name: user_penalties user_penalties_related_report_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_penalties
    ADD CONSTRAINT user_penalties_related_report_id_fkey FOREIGN KEY (related_report_id) REFERENCES public.animal_reports(id) ON DELETE SET NULL;


--
-- TOC entry 4762 (class 2606 OID 42110)
-- Name: user_penalties user_penalties_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_penalties
    ADD CONSTRAINT user_penalties_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 4741 (class 2606 OID 18553)
-- Name: users users_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- TOC entry 4965 (class 3256 OID 50153)
-- Name: admin_invite_codes Admin_Manage_Invite_Codes; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admin_Manage_Invite_Codes" ON public.admin_invite_codes TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());


--
-- TOC entry 4963 (class 3256 OID 42154)
-- Name: admin_audit_logs Admin_Read_Audit_Logs; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admin_Read_Audit_Logs" ON public.admin_audit_logs FOR SELECT TO authenticated USING (public.is_admin());


--
-- TOC entry 4961 (class 3256 OID 42152)
-- Name: report_disputes Admin_Resolve_Disputes; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admin_Resolve_Disputes" ON public.report_disputes FOR UPDATE TO authenticated USING (public.is_admin());


--
-- TOC entry 4960 (class 3256 OID 42149)
-- Name: kyc_requests Admin_Update_KYC; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admin_Update_KYC" ON public.kyc_requests FOR UPDATE TO authenticated USING (public.is_admin());


--
-- TOC entry 4966 (class 3256 OID 50155)
-- Name: system_settings Admin_Write_System_Settings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Admin_Write_System_Settings" ON public.system_settings TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());


--
-- TOC entry 4945 (class 3256 OID 18805)
-- Name: adoption_tracking Adopters can Insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Adopters can Insert" ON public.adoption_tracking FOR INSERT TO authenticated WITH CHECK ((auth.uid() = adopter_id));


--
-- TOC entry 4957 (class 3256 OID 42146)
-- Name: adoption_tracking Adopters can Update their tracking; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Adopters can Update their tracking" ON public.adoption_tracking FOR UPDATE TO authenticated USING (((auth.uid() = adopter_id) OR public.is_admin()));


--
-- TOC entry 4967 (class 3256 OID 50156)
-- Name: animal_reports Cho phép chủ nhân xóa SOS; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Cho phép chủ nhân xóa SOS" ON public.animal_reports FOR DELETE TO authenticated USING ((((auth.uid() = reporter_id) AND (status = 'OPEN'::public.report_status)) OR public.is_admin()));


--
-- TOC entry 4954 (class 3256 OID 18951)
-- Name: rescue_chats Cho phép gửi tin nhắn; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Cho phép gửi tin nhắn" ON public.rescue_chats FOR INSERT TO authenticated WITH CHECK ((auth.uid() = sender_id));


--
-- TOC entry 4951 (class 3256 OID 18855)
-- Name: animal_reports Cho phép tạo SOS mới; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Cho phép tạo SOS mới" ON public.animal_reports FOR INSERT TO authenticated WITH CHECK ((auth.uid() = reporter_id));


--
-- TOC entry 4950 (class 3256 OID 18854)
-- Name: animal_reports Cho phép xem danh sách SOS; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Cho phép xem danh sách SOS" ON public.animal_reports FOR SELECT TO authenticated USING (true);


--
-- TOC entry 4941 (class 3256 OID 18657)
-- Name: users Cho phép đọc dữ liệu public; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Cho phép đọc dữ liệu public" ON public.users FOR SELECT USING (true);


--
-- TOC entry 4942 (class 3256 OID 18658)
-- Name: users Chỉ cho phép user tự sửa thông tin của mình; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Chỉ cho phép user tự sửa thông tin của mình" ON public.users FOR UPDATE USING ((auth.uid() = id));


--
-- TOC entry 4944 (class 3256 OID 18804)
-- Name: adoption_tracking Public Read Access for Tracking; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Public Read Access for Tracking" ON public.adoption_tracking FOR SELECT USING (true);


--
-- TOC entry 4968 (class 3256 OID 50186)
-- Name: system_settings Public_Read_System_Settings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Public_Read_System_Settings" ON public.system_settings FOR SELECT TO authenticated, anon USING (true);


--
-- TOC entry 4956 (class 3256 OID 42145)
-- Name: animal_reports Quyền cập nhật SOS toàn diện; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Quyền cập nhật SOS toàn diện" ON public.animal_reports FOR UPDATE TO authenticated USING (((auth.uid() = reporter_id) OR (auth.uid() = rescuer_id) OR public.is_admin())) WITH CHECK (true);


--
-- TOC entry 4964 (class 3256 OID 42155)
-- Name: report_status_history Read_Report_Status_History; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Read_Report_Status_History" ON public.report_status_history FOR SELECT TO authenticated USING (true);


--
-- TOC entry 4969 (class 3256 OID 50187)
-- Name: report_locations_secure Reporter_Insert_Own_Secure_Location; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Reporter_Insert_Own_Secure_Location" ON public.report_locations_secure FOR INSERT TO authenticated WITH CHECK ((EXISTS ( SELECT 1
   FROM public.animal_reports
  WHERE ((animal_reports.id = report_locations_secure.report_id) AND (animal_reports.reporter_id = auth.uid())))));


--
-- TOC entry 4943 (class 3256 OID 18773)
-- Name: animal_reports Rescuer can view their own missions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Rescuer can view their own missions" ON public.animal_reports FOR SELECT USING ((auth.uid() = rescuer_id));


--
-- TOC entry 4940 (class 3256 OID 18629)
-- Name: report_locations_secure Strict_Location_Access; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Strict_Location_Access" ON public.report_locations_secure FOR SELECT USING ((EXISTS ( SELECT 1
   FROM public.animal_reports
  WHERE ((animal_reports.id = report_locations_secure.report_id) AND ((animal_reports.reporter_id = auth.uid()) OR (animal_reports.rescuer_id = auth.uid()))))));


--
-- TOC entry 4955 (class 3256 OID 42144)
-- Name: rescue_chats Strict_Rescue_Chat_Select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Strict_Rescue_Chat_Select" ON public.rescue_chats FOR SELECT TO authenticated USING ((public.is_admin() OR (EXISTS ( SELECT 1
   FROM public.animal_reports ar
  WHERE ((ar.id = rescue_chats.report_id) AND ((ar.reporter_id = auth.uid()) OR (ar.rescuer_id = auth.uid())))))));


--
-- TOC entry 4948 (class 3256 OID 18835)
-- Name: notifications System can insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "System can insert" ON public.notifications FOR INSERT WITH CHECK (true);


--
-- TOC entry 4949 (class 3256 OID 18853)
-- Name: rescue_chats Users can insert chat; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can insert chat" ON public.rescue_chats FOR INSERT WITH CHECK ((auth.uid() = sender_id));


--
-- TOC entry 4946 (class 3256 OID 18833)
-- Name: notifications Users can read own notifications; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can read own notifications" ON public.notifications FOR SELECT USING ((auth.uid() = user_id));


--
-- TOC entry 4947 (class 3256 OID 18834)
-- Name: notifications Users can update own notifications; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can update own notifications" ON public.notifications FOR UPDATE USING ((auth.uid() = user_id));


--
-- TOC entry 4952 (class 3256 OID 42150)
-- Name: report_disputes Users_And_Admin_View_Disputes; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users_And_Admin_View_Disputes" ON public.report_disputes FOR SELECT TO authenticated USING (((auth.uid() = flagged_by) OR public.is_admin()));


--
-- TOC entry 4953 (class 3256 OID 42151)
-- Name: report_disputes Users_Create_Disputes; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users_Create_Disputes" ON public.report_disputes FOR INSERT TO authenticated WITH CHECK ((auth.uid() = flagged_by));


--
-- TOC entry 4959 (class 3256 OID 42148)
-- Name: kyc_requests Users_Submit_Own_KYC; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users_Submit_Own_KYC" ON public.kyc_requests FOR INSERT TO authenticated WITH CHECK ((auth.uid() = user_id));


--
-- TOC entry 4958 (class 3256 OID 42147)
-- Name: kyc_requests Users_View_Own_KYC; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users_View_Own_KYC" ON public.kyc_requests FOR SELECT TO authenticated USING (((auth.uid() = user_id) OR public.is_admin()));


--
-- TOC entry 4962 (class 3256 OID 42153)
-- Name: user_penalties Users_View_Own_Penalties; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users_View_Own_Penalties" ON public.user_penalties FOR SELECT TO authenticated USING (((auth.uid() = user_id) OR public.is_admin()));


--
-- TOC entry 4937 (class 0 OID 42125)
-- Dependencies: 371
-- Name: admin_audit_logs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.admin_audit_logs ENABLE ROW LEVEL SECURITY;

--
-- TOC entry 4938 (class 0 OID 50074)
-- Dependencies: 373
-- Name: admin_invite_codes; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.admin_invite_codes ENABLE ROW LEVEL SECURITY;

--
-- TOC entry 4931 (class 0 OID 18609)
-- Dependencies: 358
-- Name: adoption_tracking; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.adoption_tracking ENABLE ROW LEVEL SECURITY;

--
-- TOC entry 4928 (class 0 OID 18558)
-- Dependencies: 355
-- Name: animal_reports; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.animal_reports ENABLE ROW LEVEL SECURITY;

--
-- TOC entry 4934 (class 0 OID 42047)
-- Dependencies: 368
-- Name: kyc_requests; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.kyc_requests ENABLE ROW LEVEL SECURITY;

--
-- TOC entry 4932 (class 0 OID 18818)
-- Dependencies: 359
-- Name: notifications; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

--
-- TOC entry 4935 (class 0 OID 42067)
-- Dependencies: 369
-- Name: report_disputes; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.report_disputes ENABLE ROW LEVEL SECURITY;

--
-- TOC entry 4929 (class 0 OID 18578)
-- Dependencies: 356
-- Name: report_locations_secure; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.report_locations_secure ENABLE ROW LEVEL SECURITY;

--
-- TOC entry 4930 (class 0 OID 18590)
-- Dependencies: 357
-- Name: report_status_history; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.report_status_history ENABLE ROW LEVEL SECURITY;

--
-- TOC entry 4933 (class 0 OID 18838)
-- Dependencies: 360
-- Name: rescue_chats; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.rescue_chats ENABLE ROW LEVEL SECURITY;

--
-- TOC entry 4939 (class 0 OID 50095)
-- Dependencies: 374
-- Name: system_settings; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.system_settings ENABLE ROW LEVEL SECURITY;

--
-- TOC entry 4936 (class 0 OID 42099)
-- Dependencies: 370
-- Name: user_penalties; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.user_penalties ENABLE ROW LEVEL SECURITY;

--
-- TOC entry 4927 (class 0 OID 18541)
-- Dependencies: 354
-- Name: users; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;

-- Completed on 2026-12-26 02:04:50

--
-- PostgreSQL database dump complete
--

