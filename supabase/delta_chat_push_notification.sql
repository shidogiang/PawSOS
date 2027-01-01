-- ============================================================================
-- PAWS SOS - DELTA SQL: THÔNG BÁO ĐẨY KHI CÓ TIN NHẮN CỨU HỘ MỚI (rescue_chats)
-- Tự động tạo bản ghi trong public.notifications (type = 'CHAT') cho đối tác
-- (Reporter <-> Rescuer) mỗi khi có tin nhắn/ảnh/GPS mới để đồng bộ cả Chuông
-- trong app lẫn Thông báo đẩy trên thiết bị Android qua Supabase Realtime.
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

-- Đảm bảo cả rescue_chats & notifications đã bật Supabase Realtime
DO $$
DECLARE
    v_tbl text;
BEGIN
    FOREACH v_tbl IN ARRAY ARRAY['notifications', 'rescue_chats']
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
