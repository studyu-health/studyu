// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Korean (`ko`).
class AppLocalizationsKo extends AppLocalizations {
  AppLocalizationsKo([String locale = 'ko']) : super(locale);

  @override
  String get studyu => 'StudyU';

  @override
  String get loading_message => '불러오는 중…';

  @override
  String get language => '언어';

  @override
  String get language_select_tooltip => '언어 선택';

  @override
  String get locale_en => '영어';

  @override
  String get locale_de => '독일어';

  @override
  String get navlink_error_home => '홈으로 돌아가기';

  @override
  String get imprint => '법적 고지';

  @override
  String get link_forgot_password => '비밀번호를 잊으셨나요?';

  @override
  String get link_signup_description => '계정이 없으신가요?';

  @override
  String get link_signup => '회원가입';

  @override
  String get link_login_description => '이미 계정이 있으신가요?';

  @override
  String get link_login_description2 => '작업 공간에 로그인하시겠습니까?';

  @override
  String get link_login => '로그인';

  @override
  String get action_button_login => '로그인';

  @override
  String get action_button_signup => '계정 생성';

  @override
  String get action_button_password_reset => '비밀번호 재설정';

  @override
  String get signup_tos_intro => 'StudyU의 ';

  @override
  String get signup_tos_terms_of_service => '이용 약관';

  @override
  String get signup_tos_and => ' 및 ';

  @override
  String get signup_tos_privacy_policy => '개인정보 처리방침';

  @override
  String get signup_tos_outro => '을 읽었으며 이에 동의합니다.';

  @override
  String get login_page_title => '작업 공간에 로그인';

  @override
  String get login_page_description => '디지털 N-of-1 연구로 연구를 더욱 효율적으로 진행하세요.';

  @override
  String get signup_page_title => '작업 공간 생성';

  @override
  String get signup_page_description =>
      '연구나 진료에 디지털 N-of-1 연구를 활용해 보세요. 무료로 이용할 수 있으며, 오픈소스와 오픈 사이언스를 지향합니다.';

  @override
  String get password_forgot_page_title => '비밀번호 재설정';

  @override
  String get password_forgot_page_description =>
      '가입한 이메일 주소를 입력하세요. 비밀번호 재설정 방법을 이메일로 보내드립니다.';

  @override
  String get password_recover_page_title => '새 비밀번호 설정';

  @override
  String get form_field_email => '이메일';

  @override
  String get form_field_email_hint => '이메일';

  @override
  String get form_field_password => '비밀번호';

  @override
  String get form_field_password_hint => '비밀번호';

  @override
  String get form_field_password_confirm => '비밀번호 확인';

  @override
  String get form_field_password_confirm_hint => '비밀번호를 다시 입력하세요';

  @override
  String get form_field_email_invalid => '올바른 이메일 주소를 입력하세요.';

  @override
  String get form_field_password_mustmatch => '두 비밀번호가 일치해야 합니다.';

  @override
  String form_field_password_minlength(num minLength) {
    return '비밀번호는 $minLength자 이상이어야 합니다.';
  }

  @override
  String get form_field_password_new => '새 비밀번호';

  @override
  String get form_field_password_new_hint => '새 비밀번호를 입력하세요';

  @override
  String get form_field_password_new_confirm => '새 비밀번호 확인';

  @override
  String get form_field_password_new_confirm_hint => '새 비밀번호를 다시 입력하세요';

  @override
  String get notification_password_reset_check_email =>
      '비밀번호 재설정 링크를 이메일에서 확인하세요!';

  @override
  String get notification_password_reset_success => '비밀번호가 재설정되었습니다.';

  @override
  String get notification_credentials_invalid => '로그인 정보가 올바르지 않습니다.';

  @override
  String get notification_user_already_registered => '이미 등록된 사용자입니다.';

  @override
  String get form_field_password_current => '현재 비밀번호';

  @override
  String get form_field_password_current_hint => '현재 비밀번호를 입력하세요';

  @override
  String get form_field_reset_password => '비밀번호 재설정';

  @override
  String get change_password => '비밀번호 변경';

  @override
  String get password_change_description => '계정의 새 비밀번호를 입력하세요';

  @override
  String get navlink_my_studies => '내 연구';

  @override
  String get navlink_shared_studies => '공유받은 연구';

  @override
  String get navlink_public_studies => '연구 등록부';

  @override
  String get navlink_public_studies_tooltip =>
      '연구 등록부는 StudyU 플랫폼에서 수행된 연구를 모아 공개하는 공간입니다. 오픈 사이언스의 취지에 따라 연구자와 임상의 간 협업을 돕고 연구의 투명성을 높입니다.';

  @override
  String get navlink_public_studies_description =>
      '연구 등록부는 StudyU 플랫폼에서 수행된 연구를 모아 공개하는 공간입니다. 오픈 사이언스의 취지에 따라 연구자와 임상의 간 협업을 돕고 연구의 투명성을 높입니다.';

  @override
  String get navlink_account_settings => '설정';

  @override
  String get navlink_logout => '로그아웃';

  @override
  String get date_format => '날짜 형식';

  @override
  String get time_format => '시간 형식';

  @override
  String get system => '기기 설정 따름';

  @override
  String get date_format_iso => 'ISO (2024-12-31)';

  @override
  String get date_format_european => '유럽식 (31/12/2024)';

  @override
  String get date_format_us => '미국식 (12/31/2024)';

  @override
  String get date_format_german => '독일식 (31.12.2024)';

  @override
  String get time_format_12_hour => '12시간제 (오후 2:30)';

  @override
  String get time_format_24_hour => '24시간제 (14:30)';

  @override
  String get study_status_draft => '초안';

  @override
  String get study_status_draft_description => '이 연구는 아직 초안 단계입니다.';

  @override
  String get study_status_running => '진행 중';

  @override
  String get study_status_running_description => '이 연구는 현재 진행 중입니다.';

  @override
  String get study_status_closed => '신규 등록 마감';

  @override
  String get study_status_closed_description =>
      '이 연구는 완료되었습니다.\n새로운 참여자는 더 이상 등록할 수 없습니다.';

  @override
  String get participation_open_who => '모두';

  @override
  String get participation_open_who_description =>
      '모든 StudyU 사용자는 StudyU 앱에서 연구에 등록할 수 있습니다.';

  @override
  String get participation_invite_who => '초대 전용';

  @override
  String get participation_invite_who_description =>
      '초대 코드를 받은 참여자만 StudyU 앱에서 연구에 등록할 수 있습니다.';

  @override
  String get participation_open_as_adjective => '모든 사용자가 참여할 수 있습니다';

  @override
  String get participation_invite_as_adjective => '초대받은 참여자만 참여할 수 있습니다';

  @override
  String get participation_open_launch_description =>
      '연구를 시작하면 참여 조건을 충족하는 모든 StudyU 사용자가 연구에 등록할 수 있습니다.';

  @override
  String get participation_invite_launch_description =>
      '연구를 시작하면 참여자에게 초대 코드를 보내 연구에 접속하고 등록하도록 안내할 수 있습니다.';

  @override
  String get phase_sequence_alternating => '교대 (AB AB)';

  @override
  String get phase_sequence_counterbalanced => '순서 균형 (AB BA)';

  @override
  String get phase_sequence_random => '무작위';

  @override
  String get phase_sequence_custom => '사용자 지정';

  @override
  String get phase_sequence_custom_label => '사용자 지정 순서';

  @override
  String get phase_sequence_custom_label_help => 'A와 B를 사용하여 중재 순서를 입력하세요.';

  @override
  String get form_enrollment_option_open => '공개';

  @override
  String get form_enrollment_option_invite => '비공개(초대 전용)';

  @override
  String get notification_code_deleted => '초대 코드가 삭제되었습니다.';

  @override
  String get notification_code_clipboard => '코드가 클립보드에 복사되었습니다.';

  @override
  String get notification_invite_code_copied => '초대 코드가 복사되었습니다.';

  @override
  String get notification_invite_link_copied => '초대 링크가 복사되었습니다.';

  @override
  String get notification_invitation_copied => '초대장이 복사되었습니다.';

  @override
  String get action_button_new_study => '새 연구';

  @override
  String get action_button_retry => '다시 시도';

  @override
  String get search => '검색';

  @override
  String get navlink_all_studies => '모든 연구';

  @override
  String get studies_list_header_title => '제목';

  @override
  String get studies_list_header_status => '상태';

  @override
  String get studies_list_header_participation => '참여 방식';

  @override
  String get studies_list_header_created_at => '생성일';

  @override
  String get studies_list_header_participants_enrolled => '등록 인원';

  @override
  String get studies_list_header_participants_active => '참여 중인 인원';

  @override
  String get studies_list_header_participants_completed => '완료 인원';

  @override
  String get studies_copied_draft => '초안 복사본';

  @override
  String get studies_not_found => '연구를 찾을 수 없습니다';

  @override
  String get modify_query => '검색 조건 수정';

  @override
  String studies_count_total(int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '연구 $total건',
      one: '연구 1건',
    );
    return '$_temp0';
  }

  @override
  String studies_count_filtered(int visible, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '연구 $total건',
      one: '연구 1건',
    );
    return '$_temp0 중 $visible건';
  }

  @override
  String get studies_filter_server_side_unsupported =>
      '현재 여기에서는 이 필터를 사용할 수 없습니다. 필터를 해제한 후 다시 시도하세요.';

  @override
  String get studies_empty => '아직 연구가 없습니다';

  @override
  String get studies_empty_description =>
      '연구를 처음부터 새로 만들거나, 이미 게시된 연구를 복사하여 새 초안으로 시작하세요.';

  @override
  String get studies_empty_public => '공개 연구를 찾을 수 없습니다';

  @override
  String get studies_empty_public_description =>
      '연구 등록부에 현재 필터 조건과 일치하는 연구가 없습니다.';

  @override
  String get studies_empty_shared => '공유받은 연구를 찾을 수 없습니다';

  @override
  String get studies_empty_shared_description => '아직 공유받은 연구가 없습니다.';

  @override
  String get studies_end_of_list => '모든 연구를 불러왔습니다.';

  @override
  String get studies_load_failed => '연구를 불러올 수 없습니다. 다시 시도하세요.';

  @override
  String get navlink_learn => '알아보기';

  @override
  String get navlink_study_design => '설계';

  @override
  String get navlink_study_test => '테스트';

  @override
  String get navlink_study_recruit => '모집';

  @override
  String get navlink_study_monitor => '모니터링';

  @override
  String get navlink_study_analyze => '분석';

  @override
  String get navlink_share => '공유';

  @override
  String get navlink_study_design_info => '연구 정보';

  @override
  String get navlink_study_design_enrollment => '참여 설정';

  @override
  String get navlink_study_design_interventions => '중재';

  @override
  String get navlink_study_design_measurements => '측정';

  @override
  String get navlink_unavailable_tooltip => '이 페이지를 이용할 수 없습니다.';

  @override
  String get study_settings => '연구 설정';

  @override
  String get study_settings_publish_study => '연구 게시';

  @override
  String get study_settings_publish_study_tooltip =>
      '다른 연구자와 임상의가 연구 설계를 열어 보고, 테스트하거나 검토하고, 복사본을 만들 수 있습니다. 진행 중인 연구의 참여자 정보나 연구 결과에는 접근할 수 없습니다. 해당 연구의 ‘모집’, ‘모니터링’, ‘분석’ 페이지도 이들에게는 제공되지 않습니다.';

  @override
  String get study_settings_publish_study_launch_description =>
      '연구자와 임상의 간 협업을 위해 제 연구를 StudyU 연구 등록부에 게시하는 데 동의합니다. 다른 연구자와 임상의는 저에게 연락하거나 연구 설계를 검토할 수 있지만, 제가 별도로 공유하지 않는 한 참여 관련 데이터나 결과 데이터에는 접근할 수 없습니다.';

  @override
  String get study_settings_publish_results => '결과 게시';

  @override
  String get study_settings_publish_results_tooltip =>
      '익명화된 연구 결과와 데이터를 연구 등록부에 공개합니다. 다른 연구자와 임상의가 ‘분석’ 페이지에서 결과에 접근하여 내보내고 분석할 수 있습니다. 연구 설계도 연구 등록부에 자동으로 게시됩니다.';

  @override
  String get action_button_study_launch => '연구 시작';

  @override
  String get action_button_study_close => '신규 등록 마감';

  @override
  String get notification_study_deleted => '연구가 삭제되었습니다.';

  @override
  String get notification_study_closed => '신규 등록이 마감되었습니다.';

  @override
  String get notification_study_closed_description =>
      '새로운 참여자는 더 이상 이 연구에 등록할 수 없습니다.';

  @override
  String get dialog_study_close_title => '신규 등록을 마감하시겠습니까?';

  @override
  String get dialog_study_close_description =>
      '이 연구의 신규 등록을 마감하시겠습니까? 새로운 참여자는 더 이상 등록할 수 없지만, 이미 등록한 참여자는 연구를 계속할 수 있습니다. 마감 후에는 되돌릴 수 없습니다.';

  @override
  String get dialog_study_delete_title => '영구적으로 삭제하시겠습니까?';

  @override
  String get dialog_study_delete_description =>
      '이 연구를 삭제하면 연구 설정과 저장된 모든 연구 데이터가 영구적으로 삭제됩니다.';

  @override
  String get dialog_study_delete_warning_intro =>
      '삭제하기 전에 백업을 저장하고 신규 등록 마감만으로 충분한지 검토해 주세요.';

  @override
  String get dialog_study_delete_backup_step =>
      '삭제하기 전에 연구 설정과 수집된 데이터를 백업해 두세요.';

  @override
  String get dialog_study_delete_close_step => '신규 등록을 마감하되 연구와 기존 데이터는 유지합니다.';

  @override
  String get dialog_study_delete_download_backup => '백업 다운로드';

  @override
  String get dialog_study_delete_data_confirmation =>
      '연구와 모든 관련 데이터는 영구적으로 삭제됩니다. 다시 복구할 수 없다는 점을 이해합니다.';

  @override
  String get dialog_study_delete_participant_confirmation =>
      '현재 참여자는 연구를 계속할 수 없습니다. 현재 및 이전 참여자의 모든 데이터가 삭제되어 참여자와 저 모두 사용할 수 없다는 점을 이해합니다.';

  @override
  String get dialog_study_delete_irreversible_confirmation =>
      '이 결정은 최종적이며 되돌릴 수 없습니다. 모든 데이터가 완전히 삭제되어 다시 복원할 수 없다는 점을 이해합니다.';

  @override
  String dialog_study_delete_type_name_instruction(Object studyName) {
    return '삭제를 확인하려면 연구 제목 “$studyName”을 입력하세요.';
  }

  @override
  String get dialog_study_delete_type_name_label => '연구 제목';

  @override
  String dialog_study_close_type_name_instruction(Object studyName) {
    return '신규 등록 마감을 확인하려면 연구 제목 “$studyName”을 입력하세요.';
  }

  @override
  String get dialog_study_close_type_name_label => '신규 등록을 마감할 연구 제목';

  @override
  String get dialog_study_close_irreversible_confirmation =>
      '신규 등록 마감은 최종 결정이며 되돌릴 수 없음을 이해합니다.';

  @override
  String get dialog_study_delete_close_instead => '삭제 대신 신규 등록 마감 검토';

  @override
  String get dialog_study_title_mismatch => '연구 제목이 일치하지 않습니다.';

  @override
  String dialog_delete_title(Object subject) {
    return '삭제하시겠습니까? — $subject';
  }

  @override
  String dialog_delete_description(Object subject) {
    return '$subject을(를) 삭제하시겠습니까? 이 작업은 되돌릴 수 없습니다.';
  }

  @override
  String dialog_remove_title(Object subject) {
    return '제거하시겠습니까? — $subject';
  }

  @override
  String dialog_remove_description(Object subject) {
    return '$subject을(를) 제거하시겠습니까? 이 작업은 되돌릴 수 없습니다.';
  }

  @override
  String get dialog_subject_item => '항목';

  @override
  String get dialog_subject_question => '문항';

  @override
  String get dialog_subject_screener_question => '참여 조건 확인 문항';

  @override
  String get dialog_subject_answer_option => '응답 항목';

  @override
  String get dialog_subject_intervention => '개입';

  @override
  String get dialog_subject_intervention_task => '중재 과제';

  @override
  String get dialog_subject_survey => '설문';

  @override
  String get dialog_subject_consent_item => '동의 항목';

  @override
  String get dialog_subject_report_section => '보고서 섹션';

  @override
  String get dialog_delete_invite_code_title => '초대 코드를 삭제하시겠습니까?';

  @override
  String dialog_delete_invite_code_message(Object code) {
    return '초대 코드 $code는 더 이상 누구도 사용할 수 없습니다.';
  }

  @override
  String get dialog_subject_fitbit_credentials => 'Fitbit 인증 정보';

  @override
  String get form_question_create => '새 문항';

  @override
  String get form_question_edit => '문항 편집';

  @override
  String get form_question_readonly => '문항 보기';

  @override
  String get form_field_question => '문항 내용';

  @override
  String get form_field_question_tooltip => '앱에서 참여자에게 제시할 문항을 입력하세요.';

  @override
  String get form_field_question_required => '문항 내용을 입력하세요.';

  @override
  String get form_field_question_help_text => '문항 도움말';

  @override
  String get form_field_question_help_text_tooltip =>
      '앱에서 문항 옆 도움말 아이콘과 함께 표시할 내용을 입력하세요.';

  @override
  String get form_field_question_help_text_hint =>
      '문항에 대한 추가 설명이나 응답 방법을 입력하세요';

  @override
  String get form_field_question_help_text_add => '도움말 추가';

  @override
  String get form_field_question_help_text_add_tooltip =>
      '앱에서 문항 옆 도움말 아이콘과 함께 표시할 내용을 추가하세요.';

  @override
  String get form_field_question_response_options => '응답 항목';

  @override
  String get form_field_question_response_options_tooltip =>
      '참여자가 선택할 수 있는 응답 항목을 설정하세요.';

  @override
  String get form_field_question_response_options_description =>
      '문항에 가장 적합한 응답 유형을 선택하고, 수집할 데이터에 맞게 응답 항목을 설정하세요.';

  @override
  String get question_type_choice => '선택형';

  @override
  String get question_type_free_text => '자유 입력';

  @override
  String get question_type_pain => '통증 기록';

  @override
  String get question_type_pain_description =>
      '참여자가 신체 그림에서 하나 이상의 부위를 선택하고, 통증 척도로 각 부위의 통증 정도를 기록할 수 있습니다. 특정 부위의 통증 변화를 살펴보는 데 유용합니다.';

  @override
  String get question_type_pain_functionality_title => '기능';

  @override
  String get question_type_pain_functionality_description =>
      '참여자가 신체 부위를 누르면 통증 정도를 선택하는 창이 열립니다. 부위마다 서로 다른 통증 정도를 지정할 수 있습니다. 선택한 신체 부위와 각 부위의 통증 점수가 데이터로 수집됩니다.';

  @override
  String get question_type_bool => '예/아니요';

  @override
  String get question_type_scale => '척도';

  @override
  String get question_type_image => '이미지';

  @override
  String get question_type_audio => '오디오';

  @override
  String get question_type_fitbit => 'Fitbit';

  @override
  String get form_array_response_options_bool_yes => '예';

  @override
  String get form_array_response_options_bool_no => '아니요';

  @override
  String get form_field_response_pain => '통증 기록';

  @override
  String get form_field_response_image => '이미지';

  @override
  String get form_field_response_audio => '오디오';

  @override
  String get form_field_response_audio_max_duration_label => '최대 녹음 시간(초)';

  @override
  String get form_field_response_choice_multiple => '복수 선택 허용';

  @override
  String get form_field_response_choice_multiple_tooltip =>
      '참여자가 응답 항목을 두 개 이상 선택할 수 있습니다.';

  @override
  String get form_field_response_choice_required => '하나 이상 선택 필수';

  @override
  String get form_field_response_choice_required_tooltip =>
      '참여자가 응답 항목을 하나 이상 선택하도록 설정합니다.';

  @override
  String get form_array_response_options_choice_new => '응답 항목 추가';

  @override
  String get form_array_response_options_choice_hint => '응답 항목';

  @override
  String get form_field_response_scale_min_label => '최솟값 표시 문구';

  @override
  String get form_field_response_scale_min_label_tooltip =>
      '척도의 해당 값 위치에 표시할 문구를 입력하세요.';

  @override
  String get form_field_response_scale_min_value => '최솟값';

  @override
  String get form_field_response_scale_max_label => '최댓값 표시 문구';

  @override
  String get form_field_response_scale_max_label_tooltip =>
      '척도의 해당 값 위치에 표시할 문구를 입력하세요.';

  @override
  String get form_field_response_scale_max_value => '최댓값';

  @override
  String get form_field_response_scale_label_hint => '표시 문구(선택 사항)';

  @override
  String get form_array_response_scale_mid_values => '중간 눈금 보기';

  @override
  String get form_array_response_scale_mid_values_dirty_banner =>
      '척도의 최솟값과 최댓값을 반영하기 위해 중간 눈금의 값과 표시 문구가 자동으로 초기화됩니다.';

  @override
  String get form_field_response_scale_colors_add => '양 끝 색상 추가';

  @override
  String get form_field_response_scale_color_add => '색상 추가';

  @override
  String get form_field_response_scale_color_min => '최솟값 색상';

  @override
  String get form_field_response_scale_color_max => '최댓값 색상';

  @override
  String get form_field_response_scale_color_tooltip =>
      '앱에 표시되는 척도의 색상을 설정하세요.';

  @override
  String get navlink_question_visuals => '화면 표시';

  @override
  String get navlink_question_visuals_description =>
      '앱에 표시되는 문항의 디자인을 원하는 대로 설정하세요. 수집되는 데이터는 바뀌지 않으며, 참여자가 화면을 이해하는 데 도움을 줄 수 있습니다.';

  @override
  String form_array_response_options_choice_countmin(num count) {
    return '내용이 입력된 응답 항목을 $count개 이상 설정해야 합니다.';
  }

  @override
  String form_array_response_options_choice_countmax(num count) {
    return '내용이 입력된 응답 항목은 $count개 이하로 설정해야 합니다.';
  }

  @override
  String get form_array_response_options_scale_rangevalid_min =>
      '척도의 최댓값은 최솟값보다 커야 합니다.';

  @override
  String form_array_response_options_scale_rangevalid_max(num count) {
    return '척도의 최댓값과 최솟값의 차이는 $count 이하여야 합니다.';
  }

  @override
  String get audio_recording_max_duration_rangevalid_min => '최소 녹음 시간은 1초입니다.';

  @override
  String audio_recording_max_duration_rangevalid_max(num count) {
    return '최대 녹음 시간은 $count초입니다.';
  }

  @override
  String get free_text_question_logic_not_supported =>
      '자유 입력 문항에는 아직 참여 조건 판정 규칙을 적용할 수 없습니다.';

  @override
  String get free_text_question_type_any => '모든 문자';

  @override
  String get free_text_question_type_alphanumeric => '영문자·숫자';

  @override
  String get free_text_question_type_numeric => '숫자';

  @override
  String get free_text_question_type_custom => '사용자 지정';

  @override
  String get free_text_range_label => '입력 글자 수 범위';

  @override
  String get free_text_range_label_helper => '응답에 허용할 최소 글자 수와 최대 글자 수를 입력하세요.';

  @override
  String get free_text_type_label => '허용할 입력 유형';

  @override
  String get free_text_type_label_helper => '응답에 허용할 입력 유형을 선택하세요.';

  @override
  String get free_text_type_custom_label => '정규 표현식';

  @override
  String get free_text_type_custom_label_helper => '응답에 적용할 정규 표현식을 입력하세요.';

  @override
  String get free_text_type_custom_helper => '예: 영문자만 허용하려면 [a-zA-Z]+를 입력하세요.';

  @override
  String get free_text_type_custom_explanation =>
      '정규 표현식과 일치하지 않는 입력은 허용되지 않습니다. 위에서 설정한 글자 수 제한도 함께 적용됩니다. 표현식 앞에는 ^, 뒤에는 \$가 자동으로 추가됩니다.';

  @override
  String get free_text_example_label => '입력란 예시';

  @override
  String get free_text_example_label_helper =>
      '참여자에게 표시되는 입력란의 예시입니다. 위에서 설정한 글자 수와 입력 유형 제한이 적용됩니다.';

  @override
  String get free_text_example_valid => '입력한 예시가 조건에 맞습니다.';

  @override
  String get free_text_example_default_helper =>
      '여기에 내용을 입력하여 입력 조건이 제대로 적용되는지 확인하세요.';

  @override
  String free_text_validation_min_length(num countMin) {
    return '$countMin자 이상 입력하세요.';
  }

  @override
  String free_text_validation_max_length(num countMax) {
    return '$countMax자 이하로 입력하세요.';
  }

  @override
  String get free_text_validation_pattern => '지정된 형식에 맞게 입력하세요.';

  @override
  String get free_text_validation_number => '숫자를 입력하세요.';

  @override
  String free_text_example_explanation(
    String type,
    num countMin,
    num countMax,
  ) {
    return '$type 유형의 입력을 $countMin~$countMax자 범위에서 허용합니다.';
  }

  @override
  String free_text_example_explanation_custom(String type) {
    return '정규 표현식 조건에 맞는 $type 유형의 입력을 허용합니다.';
  }

  @override
  String get free_text_question_type_any_explanation => '모든 입력이 허용됩니다.';

  @override
  String get free_text_question_type_alphanumeric_explanation =>
      '영문자와 숫자만 입력할 수 있습니다.';

  @override
  String get free_text_question_type_numeric_explanation =>
      '특수 문자를 제외한 숫자만 입력할 수 있습니다.';

  @override
  String get free_text_question_type_custom_explanation =>
      '지정된 정규 표현식에 맞게 입력하세요.';

  @override
  String get question_type_date => '날짜/시간';

  @override
  String get date_min_date_label => '가장 이른 날짜';

  @override
  String get date_min_date_label_helper => '참여자가 선택할 수 있는 가장 이른 날짜';

  @override
  String get date_max_date_label => '가장 늦은 날짜';

  @override
  String get date_max_date_label_helper => '참여자가 선택할 수 있는 가장 늦은 날짜';

  @override
  String get date_picker_hint => '날짜 선택';

  @override
  String get time_picker_hint => '시간 선택';

  @override
  String get date_input_type_label => '입력 유형';

  @override
  String get date_input_type_label_helper => '수집할 정보를 선택하세요.';

  @override
  String get date_input_type_date => '날짜만';

  @override
  String get date_input_type_time => '시간만';

  @override
  String get date_input_type_datetime => '날짜와 시간';

  @override
  String get date_default_option_label => '기본값';

  @override
  String get date_default_option_label_helper => '참여자에게 처음 표시할 값을 선택하세요.';

  @override
  String get date_default_option_none => '기본값 없음';

  @override
  String get date_default_option_today => '오늘';

  @override
  String get date_default_option_now => '현재 시간';

  @override
  String get date_default_option_specific => '특정 날짜/시간';

  @override
  String get date_default_specific_date_label => '기본 날짜';

  @override
  String get date_default_specific_date_label_helper => '미리 선택될 날짜';

  @override
  String get date_default_specific_time_label => '기본 시간';

  @override
  String get date_default_specific_time_label_helper => '미리 선택될 시간';

  @override
  String get date_min_time_label => '가장 이른 시간';

  @override
  String get date_min_time_label_helper => '참여자가 선택할 수 있는 가장 이른 시간';

  @override
  String get date_max_time_label => '가장 늦은 시간';

  @override
  String get date_max_time_label_helper => '참여자가 선택할 수 있는 가장 늦은 시간';

  @override
  String get date_validation_min_greater_than_max =>
      '선택 가능한 가장 이른 날짜는 가장 늦은 날짜보다 뒤일 수 없습니다.';

  @override
  String get date_validation_default_today_before_min =>
      '‘오늘’은 선택 가능한 날짜 범위보다 앞섭니다.';

  @override
  String get date_validation_default_today_after_max =>
      '‘오늘’은 선택 가능한 날짜 범위를 지났습니다.';

  @override
  String get date_validation_default_specific_before_min =>
      '기본 날짜가 선택 가능한 날짜 범위보다 앞섭니다.';

  @override
  String get date_validation_default_specific_after_max =>
      '기본 날짜가 선택 가능한 날짜 범위를 지났습니다.';

  @override
  String get fitbit_question_title => 'Fitbit';

  @override
  String get navlink_question_visibility_logic => '표시 조건';

  @override
  String get form_array_question_visibility_logic_title => '문항 표시 조건';

  @override
  String get form_array_question_visibility_logic_question_tooltip =>
      '이 문항에는 표시 조건이 설정되어 있습니다. 조건이 충족될 때만 참여자에게 표시됩니다.';

  @override
  String get form_array_question_visibility_logic_description =>
      '이 문항의 표시 조건을 설정하세요. 조건이 충족될 때만 참여자에게 문항이 표시됩니다.';

  @override
  String get form_array_question_visibility_logic_tooltip =>
      '조건은 연구의 다른 문항에 대한 응답을 기준으로 설정합니다. 현재 문항 뒤에 오는 문항만 표시 조건에 사용할 수 있습니다.';

  @override
  String get form_array_question_visibility_logic_grouping_title => '조건 결합 방식';

  @override
  String get form_array_question_visibility_logic_grouping_and_title =>
      '모두 충족(AND)';

  @override
  String get form_array_question_visibility_logic_grouping_or_title =>
      '하나 이상 충족(OR)';

  @override
  String get from_array_question_visibility_logic_no_conditions =>
      '아직 설정된 조건이 없습니다.';

  @override
  String get form_array_question_visibility_logic_question_title => '문항';

  @override
  String get form_array_question_visibility_logic_comparator_title => '비교 연산자';

  @override
  String get form_array_question_visibility_logic_true => '참';

  @override
  String get form_array_question_visibility_logic_false => '거짓';

  @override
  String get form_array_question_visibility_logic_value_title => '값';

  @override
  String get form_array_question_visibility_logic_add_condition_button =>
      '조건 추가';

  @override
  String
  get form_array_question_visibility_logic_add_condition_disabled_tooltip =>
      '조건에 사용할 수 있는 문항이 없습니다. 현재 문항 뒤에 오는 문항만 표시 조건에 사용할 수 있습니다.';

  @override
  String get form_array_question_visibility_logic_is_true => '참임';

  @override
  String get form_array_question_visibility_logic_is_false => '거짓임';

  @override
  String get form_array_question_visibility_logic_is => '같음';

  @override
  String get form_array_question_visibility_logic_is_not => '같지 않음';

  @override
  String get form_array_question_visibility_logic_contains => '포함';

  @override
  String get form_array_question_visibility_logic_does_not_contain => '포함하지 않음';

  @override
  String get form_array_question_visibility_logic_shorter_than => '길이가 더 짧음';

  @override
  String get form_array_question_visibility_logic_shorter_than_or_equal_to =>
      '길이가 같거나 더 짧음';

  @override
  String get form_array_question_visibility_logic_longer_than => '길이가 더 김';

  @override
  String get form_array_question_visibility_logic_longer_than_or_equal_to =>
      '길이가 같거나 더 김';

  @override
  String get form_array_question_visibility_logic_same_length_as => '길이가 같음';

  @override
  String get form_array_question_visibility_logic_different_length_as =>
      '길이가 다름';

  @override
  String get form_array_question_visibility_logic_not => '부정(NOT)';

  @override
  String get form_array_question_visibility_logic_always_true => '항상 참';

  @override
  String get form_array_question_visibility_logic_preview_description =>
      '다음 조건이 충족되면 이 문항을 표시합니다:';

  @override
  String get form_array_question_visibility_logic_unknown_expression =>
      '알 수 없는 조건식';

  @override
  String get form_mode_visibility_create => '조건 생성';

  @override
  String get form_mode_visibility_edit => '조건 편집';

  @override
  String get form_mode_visibility_readonly => '조건 보기';

  @override
  String get validation_number_required => '숫자를 입력해야 합니다.';

  @override
  String get banner_study_readonly_title => '이 연구는 편집할 수 없습니다.';

  @override
  String get banner_study_readonly_description =>
      '소유자 또는 공동 작업자로 지정된 연구만 수정할 수 있습니다. 이미 시작된 연구는 누구도 수정할 수 없습니다.';

  @override
  String get banner_study_closed_title => '이 연구는 신규 등록이 마감되었습니다.';

  @override
  String get banner_study_closed_description =>
      '새로운 참여자는 더 이상 이 연구에 등록할 수 없습니다.';

  @override
  String get form_section_scheduling => '일정 및 순응도 관리';

  @override
  String get form_section_scheduling_description =>
      '참여자의 과제 수행을 돕기 위해 과제를 완료할 수 있는 시간대를 제한하고, 지정한 시각에 알림을 보내도록 설정할 수 있습니다.';

  @override
  String get form_field_has_reminder => '앱 알림';

  @override
  String get form_field_has_reminder_tooltip =>
      '지정한 시각에 StudyU 앱에서 참여자의 휴대전화로 알림을 보내려면 이 옵션을 선택하세요.';

  @override
  String get form_field_has_reminder_label => '알림 전송';

  @override
  String get form_field_time_of_day_hint => 'hh:mm';

  @override
  String get form_field_time_restriction => '과제 수행 시간 제한';

  @override
  String get form_field_time_restriction_tooltip =>
      '참여자가 과제를 완료해야 하는 시간대를 지정하세요. 지정된 시간대 밖에서는 과제를 완료할 수 없으며, 해당 시간대 안에 완료하지 않은 과제는 데이터 수집 시 누락으로 처리됩니다.';

  @override
  String get form_field_time_restriction_description =>
      'Tasks are available from 00:00 to 23:59 by default; set a narrower window if needed.';

  @override
  String get form_field_time_restriction_start_hint => '시작 시간';

  @override
  String get form_field_time_restriction_end_hint => '종료 시간';

  @override
  String get form_study_design_info_description =>
      '참여자에게 안내할 연구의 기본 정보를 입력하세요. 연구를 연구 등록부에 게시하면 다른 연구자와 임상의도 이 정보를 볼 수 있습니다.';

  @override
  String get form_field_study_title => '연구 제목';

  @override
  String get form_field_study_title_tooltip => 'StudyU 앱에 표시할 연구 제목을 입력하세요.';

  @override
  String get form_field_study_title_required => '연구 제목을 입력하세요.';

  @override
  String get form_field_study_title_default => '제목 없는 연구';

  @override
  String get form_field_study_description => '설명';

  @override
  String get form_field_study_description_tooltip =>
      '참여자에게 안내할 연구 내용을 간단히 요약하세요.';

  @override
  String get form_field_study_description_hint => '참여자에게 안내할 연구 내용을 간단히 요약하세요.';

  @override
  String get form_field_study_description_required => '연구 설명을 입력하세요.';

  @override
  String get form_field_study_icon_required => '연구에 사용할 아이콘을 선택하세요.';

  @override
  String get form_section_publisher => '연구 게시자 및 연락처';

  @override
  String get form_section_publisher_description =>
      '참여자는 이 연락처 정보를 이용하여 StudyU 앱에서 연구 담당자에게 문의할 수 있습니다. 다른 연구자나 임상의는 연구 등록부에 연구를 게시하는 데 동의한 경우에만 이 정보를 통해 연락할 수 있습니다.';

  @override
  String get form_field_organization => '책임 기관';

  @override
  String get form_field_organization_required => '책임 기관을 입력하세요.';

  @override
  String get form_field_review_board => '기관생명윤리위원회(IRB)';

  @override
  String get form_field_review_board_required =>
      '연구를 심의하는 기관생명윤리위원회(IRB)를 입력하세요.';

  @override
  String get form_field_review_board_number => 'IRB 연구계획서 번호';

  @override
  String get form_field_review_board_number_required => 'IRB 연구계획서 번호를 입력하세요.';

  @override
  String get form_field_researchers => '담당자';

  @override
  String get form_field_researchers_required => '연구를 담당하는 연구자를 입력하세요.';

  @override
  String get form_field_website => '웹사이트';

  @override
  String get form_field_website_pattern => '문의용 웹사이트의 올바른 URL을 입력하세요.';

  @override
  String get form_field_contact_email => '이메일';

  @override
  String get form_field_contact_email_required => '문의용 이메일 주소를 입력하세요.';

  @override
  String get form_field_contact_email_email => '올바른 형식의 문의용 이메일 주소를 입력하세요.';

  @override
  String get form_field_contact_phone => '전화번호';

  @override
  String get form_field_contact_phone_required => '참여자가 문의할 수 있는 전화번호를 입력하세요.';

  @override
  String get form_field_contact_additional_info => '추가 정보';

  @override
  String get form_study_design_enrollment_description =>
      '연구 참여 대상, 충족해야 할 참여 조건, 참여 시 동의해야 할 내용을 설정하세요.';

  @override
  String get form_field_enrollment_type => '참여 대상 범위';

  @override
  String get form_field_enrollment_type_open_description =>
      '모든 StudyU 사용자가 연구에 등록할 수 있습니다. 참여 조건을 설정한 경우에는 해당 조건을 충족해야 합니다.';

  @override
  String get form_field_enrollment_type_invite_description =>
      '선정된 참여자만 지정된 초대 코드로 연구에 등록할 수 있습니다. 모집할 참여자가 미리 정해져 있다면 이 옵션을 선택하세요.';

  @override
  String get form_array_screener_questions_title => '참여 조건';

  @override
  String get form_array_screener_questions_description =>
      '참여 조건 확인 문항을 추가하면 연구에 참여할 수 있는지 판단하는 데 도움이 됩니다. 초대 전용 연구에서 연구진이 참여 가능 여부를 직접 확인하고 모집한 뒤 StudyU로 초대하는 경우에는 이 문항을 추가하지 않아도 됩니다.';

  @override
  String get form_array_screener_questions_new => '참여 조건 확인 문항 추가';

  @override
  String get form_array_screener_questions_test => '참여 조건 확인 테스트';

  @override
  String get form_array_consent_items_title => '참여자 동의';

  @override
  String get form_array_consent_items_description =>
      '참여자가 StudyU 앱에서 연구에 등록할 때 동의해야 할 내용을 입력하세요. StudyU에서 모집하기 전에 다른 방법으로 참여 동의를 받는 경우에는 여기에 동의 내용을 추가하지 않아도 됩니다.';

  @override
  String get form_array_consent_items_new => '동의 문구 추가';

  @override
  String get form_array_consent_items_test => '동의 절차 테스트';

  @override
  String get form_screener_question_create => '새 참여 조건 확인 문항';

  @override
  String get form_screener_question_edit => '참여 조건 확인 문항 편집';

  @override
  String get form_screener_question_readonly => '참여 조건 확인 문항 보기';

  @override
  String get form_screener_question_logic_qualify => '참여 가능';

  @override
  String get form_screener_question_logic_disqualify => '참여 불가';

  @override
  String get navlink_screener_question_content => '내용';

  @override
  String get navlink_screener_question_logic => '참여 조건 판정';

  @override
  String get form_array_screener_question_logic_title => '참여 조건 판정 규칙';

  @override
  String get form_array_screener_question_logic_description =>
      '어떤 응답이 연구 등록을 허용하거나 제한하는지 설정하세요. 연구에 등록하려면 참여 조건 확인 설문의 해당 문항에서 ‘참여 가능’으로 지정한 응답 항목을 하나 이상 선택하고, ‘참여 불가’로 지정한 항목은 하나도 선택하지 않아야 합니다.';

  @override
  String get form_array_screener_question_logic_tooltip =>
      '참여자가 각 응답 항목을 선택했을 때 참여 가능으로 판정할지, 참여 불가로 판정할지 설정하세요.';

  @override
  String get form_array_screener_question_logic_dirty_banner =>
      '선택 가능한 응답 항목을 반영하기 위해 이 설정이 자동으로 초기화됩니다. 별도로 ‘참여 불가’로 지정하지 않은 항목은 모두 기본적으로 ‘참여 가능’으로 설정됩니다.';

  @override
  String get form_consent_create => '새 참여자 동의 항목';

  @override
  String get form_consent_edit => '참여자 동의 항목 편집';

  @override
  String get form_consent_readonly => '참여자 동의 항목 보기';

  @override
  String get form_field_consent_title => '제목';

  @override
  String get form_field_consent_title_tooltip =>
      '참여자가 읽고 동의해야 할 내용에 짧은 제목을 붙여 주세요.\n앱의 동의 화면에는 각 동의 항목의 제목과 아이콘이 카드 형태로 표시됩니다.';

  @override
  String get form_field_consent_title_hint => '짧은 제목을 입력하세요';

  @override
  String get form_field_consent_title_required => '참여자 동의 항목의 제목을 입력하세요.';

  @override
  String get form_field_consent_text => '본문';

  @override
  String get form_field_consent_text_tooltip =>
      '참여자가 연구에 등록할 때 읽고 동의해야 할 내용을 입력하세요.\n앱의 동의 화면에서 해당 카드를 누르면 이 내용이 표시됩니다.';

  @override
  String get form_field_consent_text_hint => '참여자가 읽고 동의해야 할 내용 전체를 입력하세요';

  @override
  String get form_field_consent_text_required => '참여자 동의 내용을 입력하세요.';

  @override
  String get form_study_design_interventions_description =>
      '비교할 중재 단계와 적용 순서, 반복 횟수를 설정하세요. N-of-1 연구에서는 한 명의 참여자가 미리 정한 순서에 따라 각 중재 단계를 한 번 또는 여러 번 거칩니다(다중 교차시험). 각 중재는 해당 단계에서 수행할 하나 이상의 과제로 구성됩니다.\n\n참고: 중재를 세 개 이상 설정하면 참여자는 연구 시작 시 비교할 중재 두 개를 자유롭게 선택할 수 있습니다.';

  @override
  String get link_n_of_1_learn_more => 'N-of-1 연구에 대해 더 알아보기';

  @override
  String get link_n_of_1_learn_more_url =>
      'https://www.ncbi.nlm.nih.gov/pmc/articles/PMC3118090/pdf/nihms297482.pdf';

  @override
  String form_array_interventions_minlength(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '비교할 중재를 최소 두 개 설정해야 합니다.',
      two: '비교할 중재를 최소 두 개 설정해야 합니다.',
    );
    return '$_temp0';
  }

  @override
  String get form_array_interventions => '중재 단계';

  @override
  String get form_array_interventions_new => '중재 추가';

  @override
  String get form_array_interventions_empty_title => '설정된 중재가 없습니다';

  @override
  String get form_array_interventions_empty_description =>
      '비교할 중재를 최소 두 개 설정해야 합니다.';

  @override
  String get form_field_intervention_title => '제목';

  @override
  String get form_field_intervention_title_required => '중재 제목을 입력하세요.';

  @override
  String get form_field_intervention_title_default => '제목 없는 중재';

  @override
  String get form_field_intervention_title_tooltip =>
      'StudyU 앱에 표시할 중재 단계의 제목을 입력하세요.';

  @override
  String get form_field_intervention_description => '설명';

  @override
  String get form_field_intervention_description_tooltip =>
      '중재 단계가 시작되거나 참여자가 연구 일정에서 해당 단계를 눌렀을 때 표시할 설명을 입력하세요.';

  @override
  String get form_field_intervention_description_hint => '참여자에게 중재 단계를 설명하세요';

  @override
  String get form_array_intervention_tasks => '중재 과제';

  @override
  String get form_array_intervention_tasks_description =>
      '참여자가 이 중재 단계에서 수행할 과제를 하나 이상 설정하세요. StudyU 앱에서 매일 해당 과제를 완료하도록 안내합니다.';

  @override
  String get form_array_intervention_tasks_new => '중재 과제 추가';

  @override
  String get form_array_intervention_tasks_empty_title => '설정된 중재 과제가 없습니다';

  @override
  String get form_array_intervention_tasks_empty_description =>
      '이 중재 단계에서 참여자가 수행할 과제를 최소 하나 설정해야 합니다.';

  @override
  String form_array_intervention_tasks_minlength(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '이 중재 단계에서 참여자가 수행할 과제를 최소 하나 설정해야 합니다.',
      one: '이 중재 단계에서 참여자가 수행할 과제를 최소 하나 설정해야 합니다.',
    );
    return '$_temp0';
  }

  @override
  String get form_intervention_task_create => '새 중재 과제';

  @override
  String get form_intervention_task_edit => '중재 과제 편집';

  @override
  String get form_intervention_task_readonly => '중재 과제 보기';

  @override
  String get form_field_intervention_task_title => '제목';

  @override
  String get form_field_intervention_task_default => '제목 없는 과제';

  @override
  String get form_field_intervention_task_title_tooltip =>
      'StudyU 앱의 일일 과제 안내에 표시할 중재 과제 제목을 입력하세요.';

  @override
  String get form_field_intervention_task_title_required => '중재 과제 제목을 입력하세요.';

  @override
  String get form_field_intervention_task_description => '설명';

  @override
  String get form_field_intervention_task_description_tooltip =>
      'StudyU 앱에서 일일 과제 안내를 눌렀을 때 표시할 자세한 설명을 입력하세요.';

  @override
  String get form_field_intervention_task_description_hint =>
      '수행할 과제에 대한 자세한 설명이나 안내 동영상 링크 등을 입력하세요';

  @override
  String get form_field_intervention_task_mark_as_completed_label =>
      '참여자의 ‘완료’ 표시 필수';

  @override
  String get form_section_crossover_schedule => '연구 일정';

  @override
  String get navlink_crossover_schedule_test => '일정 테스트';

  @override
  String get form_field_crossover_schedule_sequence => '중재 적용 순서';

  @override
  String get form_field_crossover_schedule_sequence_tooltip =>
      '연구 일정에서 중재 단계를 어떤 순서로 적용할지 선택하세요.';

  @override
  String get form_field_crossover_schedule_sequence_description =>
      '각 참여자에게 적용되는 기본 중재 순서입니다. 초대 전용 연구에서는 참여자별로 기본 순서 대신 다른 순서를 지정할 수 있습니다.';

  @override
  String get form_field_crossover_schedule_phase_length => '단계별 기간';

  @override
  String get form_field_crossover_schedule_phase_length_tooltip =>
      '한 단계가 지속되는 일수입니다. 한 단계는 동일한 중재를 연속으로 적용하는 구간을 뜻합니다(예: A 또는 B를 7일간 적용).';

  @override
  String form_field_crossover_schedule_phase_length_range(num min, num max) {
    return '각 중재 단계의 기간은 $min~$max일이어야 합니다.';
  }

  @override
  String get form_field_amount_days => '일';

  @override
  String get form_field_crossover_schedule_num_cycles => '반복 주기 수';

  @override
  String get form_field_crossover_schedule_num_cycles_tooltip =>
      '교대 / 순서 균형 / 무작위:\n두 중재 단계를 한 쌍으로 묶어 반복하는 횟수입니다. 한 주기는 두 단계로 구성됩니다(예: AB 또는 BA).\n\n사용자 지정:\n설정한 전체 중재 순서를 반복하는 횟수입니다. 한 주기는 지정한 순서 전체를 뜻합니다(예: ABBAA).';

  @override
  String form_field_crossover_schedule_num_cycles_range(num min, num max) {
    return '연구 일정의 반복 주기 수는 $min~$max여야 합니다.';
  }

  @override
  String get form_field_amount_crossover_schedule_num_cycles => '주기';

  @override
  String get form_field_crossover_schedule_include_baseline => '기초 관찰 기간';

  @override
  String get form_field_crossover_schedule_include_baseline_tooltip =>
      '연구 시작 시 중재를 적용하지 않는 기초 관찰 기간을 추가하세요.';

  @override
  String get form_field_crossover_schedule_include_baseline_label => '일정에 포함';

  @override
  String get form_study_design_measurements_description =>
      '연구 기간 동안 참여자로부터 수집할 데이터를 설정하세요. 주된 목적은 중재의 효과를 평가하는 것입니다. 참여자는 StudyU 앱에서 매일 제공되는 하나 이상의 설문에 직접 응답합니다. 연구를 시작하면 수집된 데이터와 결과를 ‘분석’ 페이지에서 확인할 수 있습니다.';

  @override
  String form_array_measurements_minlength(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '중재 효과를 평가하려면 설문을 최소 하나 설정해야 합니다.',
      one: '중재 효과를 평가하려면 설문을 최소 하나 설정해야 합니다.',
    );
    return '$_temp0';
  }

  @override
  String get form_array_measurements_surveys => '설문';

  @override
  String get form_array_measurements_surveys_new => '설문 추가';

  @override
  String get form_array_measurements_surveys_empty_title => '설정된 설문이 없습니다';

  @override
  String get form_array_measurements_surveys_empty_description =>
      '중재 효과를 평가하려면 설문을 최소 하나 설정해야 합니다.';

  @override
  String get form_field_measurement_survey_title => '설문 제목';

  @override
  String get form_field_measurement_survey_title_required => '설문 제목을 입력하세요.';

  @override
  String get form_field_measurement_survey_title_default => '제목 없는 설문';

  @override
  String get form_field_measurement_survey_title_tooltip =>
      'StudyU 앱에 표시할 설문 제목을 입력하세요.';

  @override
  String get form_field_measurement_survey_intro_text => '시작 안내 문구';

  @override
  String get form_field_measurement_survey_intro_text_tooltip =>
      '설문 시작 시 처음 표시할 안내 문구를 입력하세요.';

  @override
  String get form_field_measurement_survey_intro_text_hint => '예: 환영 인사와 설문 안내';

  @override
  String get form_field_measurement_survey_outro_text => '종료 안내 문구';

  @override
  String get form_field_measurement_survey_outro_text_tooltip =>
      '설문을 완료한 뒤 마지막에 표시할 안내 문구를 입력하세요.';

  @override
  String get form_field_measurement_survey_outro_text_hint =>
      '예: 설문을 완료한 참여자에게 감사 인사';

  @override
  String get form_array_measurement_survey_questions => '문항';

  @override
  String get form_array_measurement_survey_questions_new => '문항 추가';

  @override
  String get form_array_measurement_survey_questions_empty_title =>
      '설정된 문항이 없습니다';

  @override
  String get form_array_measurement_survey_questions_empty_description =>
      '중재 효과를 평가하려면 문항을 최소 하나 설정해야 합니다.';

  @override
  String form_array_measurement_survey_questions_minlength(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '중재 효과를 평가하려면 문항을 최소 하나 설정해야 합니다.',
      one: '중재 효과를 평가하려면 문항을 최소 하나 설정해야 합니다.',
    );
    return '$_temp0';
  }

  @override
  String get report_status_primary => '주요';

  @override
  String get report_status_secondary => '보조';

  @override
  String get report_status_primary_description => '주요 보고서';

  @override
  String get report_status_secondary_description => '보조 보고서';

  @override
  String get form_report_create => '새 보고서';

  @override
  String get form_report_edit => '보고서 편집';

  @override
  String get form_report_readonly => '보고서 보기';

  @override
  String get form_field_report_title_required => '보고서 제목을 입력하세요.';

  @override
  String get form_field_report_text_required => '보고서 설명을 입력하세요.';

  @override
  String get form_array_reports_empty_title => '설정된 보고서가 없습니다';

  @override
  String get form_array_report_items_title => '보고서';

  @override
  String get form_array_report_items_description =>
      '참여자에게 제공할 보고서의 형식을 설정하세요. 보고서는 여러 섹션으로 구성되며 첫 번째 섹션이 주요 섹션입니다. 각 섹션에서 데이터를 평균으로 제시할지, 참여자 데이터의 선형 회귀 분석으로 제시할지 선택할 수 있습니다. 일별, 단계별 또는 중재별로 결과를 표시하도록 설정할 수 있습니다. 데이터 소스는 해당 섹션에 사용할 관찰 항목을 지정합니다.';

  @override
  String get form_array_reports_empty_description =>
      '참여자에게 결과를 안내하려면 보고서를 최소 하나 설정해야 합니다.';

  @override
  String get form_array_reports_new => '새 보고서 추가';

  @override
  String get form_field_report_title => '제목';

  @override
  String get form_field_report_title_tooltip => '보고서의 짧은 제목을 입력하세요.';

  @override
  String get form_field_report_title_hint => '짧은 제목을 입력하세요';

  @override
  String get form_field_report_text => '보고서 설명';

  @override
  String get form_field_report_text_tooltip => '보고서 설명을 입력하세요.';

  @override
  String get form_field_report_text_hint => '보고서 설명을 입력하세요';

  @override
  String get form_field_report_section_type => '보고서 유형';

  @override
  String get form_field_report_section_type_tooltip => '보고서 유형을 선택하세요.';

  @override
  String get form_field_report_section_type_description =>
      '보고서에 맞는 보고서 유형을 선택하세요.';

  @override
  String get form_field_report_improvementDirection_title => '개선 방향';

  @override
  String get form_field_report_improvementDirection_tooltip =>
      '측정값이 어느 방향으로 변하면 개선된 것으로 볼지 설정하세요.';

  @override
  String get reportSection_type_average => '평균';

  @override
  String get reportSection_type_textual_summary => '텍스트 요약';

  @override
  String get reportSection_type_gauge_comparison => '게이지 비교';

  @override
  String get reportSection_type_descriptive_statistics => '기술통계';

  @override
  String get form_field_report_average_temporalAggregation_title => '시간 단위별 집계';

  @override
  String get form_field_report_average_temporalAggregation_tooltip =>
      '데이터를 집계할 시간 단위를 설정하세요.';

  @override
  String get reportSection_type_temporalAggregation_day => '일';

  @override
  String get reportSection_type_temporalAggregation_phase => '단계';

  @override
  String get reportSection_type_temporalAggregation_intervention => '중재';

  @override
  String get form_field_report_temporalAggregation_required =>
      '시간 단위별 집계 방식을 선택하세요.';

  @override
  String get reportSection_type_linearRegression => '선형 회귀';

  @override
  String get reportSection_type_improvementDirection_positive => '값이 증가할수록 개선';

  @override
  String get reportSection_type_improvementDirection_negative => '값이 감소할수록 개선';

  @override
  String get form_field_report_improvementDirection_required => '개선 방향을 선택하세요.';

  @override
  String get form_field_report_linearRegression_alpha_title => '알파(α) 설정값';

  @override
  String get form_field_report_linearRegression_alpha_tooltip =>
      '알파(α) 값을 설정하세요.';

  @override
  String get form_field_report_linearRegression_alpha_hint => '숫자를 입력하세요';

  @override
  String get form_field_report_alphaConfidence_number => '알파(α) 값은 숫자여야 합니다.';

  @override
  String get form_field_report_data_source_title => '데이터 소스';

  @override
  String get form_field_report_data_source_tooltip =>
      '보고서의 해당 섹션에 사용할 관찰 항목을 선택합니다. 척도 문항처럼 결과가 숫자로 기록되는 문항이어야 합니다.';

  @override
  String get form_field_report_data_source_required => '데이터 소스를 선택하세요.';

  @override
  String get form_field_report_select_aggregation => '집계 단위를 선택하세요.';

  @override
  String get study_test_page_description =>
      '테스트 모드에서는 참여자의 입장에서 연구를 체험할 수 있습니다.';

  @override
  String get navlink_study_test_help => '어떻게 사용하나요?';

  @override
  String get study_test_app_nav_title => '페이지 선택:';

  @override
  String get navlink_study_test_app_overview => '연구 개요';

  @override
  String get navlink_study_test_app_eligibility => '참여 가능 여부 확인';

  @override
  String get navlink_study_test_app_intervention => '중재 선택';

  @override
  String get navlink_study_test_app_intervention_disabled =>
      '설정된 중재가 세 개 미만이므로 중재 선택 기능을 사용할 수 없습니다. 이 경우 중재는 자동으로 선택됩니다.';

  @override
  String get navlink_study_test_app_consent => '동의';

  @override
  String get navlink_study_test_app_journey => '일정';

  @override
  String get navlink_study_test_app_dashboard => '일일 대시보드';

  @override
  String get action_button_study_test_reset => '재설정';

  @override
  String get action_button_study_test_open_new_tab => '새 탭에서 열기';

  @override
  String get preview_overlay_health_checking_title => '앱 사용 가능 여부 확인 중';

  @override
  String get preview_overlay_connecting_title => '앱 미리보기에 연결 중';

  @override
  String get preview_overlay_loading_title => '앱 미리보기를 불러오는 중';

  @override
  String preview_overlay_health_checking_description_local(String url) {
    return '$url에서 StudyU 앱이 실행 중인지 확인 중입니다.';
  }

  @override
  String preview_overlay_health_checking_description_remote(String url) {
    return '$url의 참여자용 앱에 접속할 수 있는지 확인 중입니다.';
  }

  @override
  String get preview_overlay_connecting_description_local =>
      '로컬 StudyU 앱에 접속할 수 있습니다. 연결을 설정하는 중입니다.';

  @override
  String get preview_overlay_connecting_description_remote =>
      '참여자용 앱에 접속할 수 있습니다. 연결을 설정하는 중입니다.';

  @override
  String get preview_overlay_loading_description_local =>
      '앱 미리보기에 연결되었습니다. 휴대전화 모양의 화면 안에서 앱을 불러오는 중입니다.';

  @override
  String get preview_overlay_loading_description_remote =>
      '앱 미리보기에 연결되었습니다. 참여자용 앱을 불러오는 중입니다.';

  @override
  String get preview_overlay_local_unavailable_title =>
      '로컬 앱 미리보기를 사용할 수 없습니다.';

  @override
  String get preview_overlay_remote_unavailable_title => '앱 점검 중';

  @override
  String get preview_overlay_local_unavailable_message =>
      '로컬 StudyU 앱에 접속할 수 없습니다.';

  @override
  String get preview_overlay_remote_unavailable_message =>
      'StudyU 모바일 앱을 일시적으로 이용할 수 없거나 앱이 점검 중입니다. 잠시 후 다시 시도해 주세요.';

  @override
  String get preview_overlay_could_not_load => 'StudyU 앱 미리보기를 불러올 수 없습니다.';

  @override
  String get preview_overlay_preview_not_opened =>
      '현재 StudyU 앱 미리보기를 열 수 없습니다.';

  @override
  String get banner_study_test_unavailable => '다음 정보를 수정해야 테스트 모드를 사용할 수 있습니다:';

  @override
  String get banner_study_preview_unavailable =>
      '다음 정보를 수정해야 미리보기를 사용할 수 있습니다:';

  @override
  String get dialog_study_test_help_title => '연구를 테스트해 보세요!';

  @override
  String get dialog_study_test_help_description =>
      '이 페이지에서는 참여자의 입장에서 연구를 체험할 수 있습니다. 필요에 맞게 연구 설계를 조정하고 모든 기능이 정상적으로 작동하는지 확인해 보세요.';

  @override
  String get dialog_study_test_section_tips => '⭐ 활용 팁';

  @override
  String get dialog_study_test_section_tips_text =>
      '• 왼쪽 위 메뉴에서 연구의 각 화면을 빠르게 미리 보고 이동할 수 있습니다.\n• 앱의 대시보드에서 ‘다음 날’을 눌러 참여 일정을 빠르게 진행할 수 있습니다.\n• ‘분석’ 탭에서 최근 테스트 세션의 데이터를 내보내고 분석하여 결과가 어떻게 표시되는지 확인할 수 있습니다.\n• 처음부터 다시 체험하려면 모든 데이터를 초기화한 뒤 새 테스트 사용자로 등록하세요.';

  @override
  String get dialog_study_test_download_url_intro => '• 휴대전화에 ';

  @override
  String get dialog_study_test_download_url =>
      'https://github.com/hpi-studyu/studyu#app-stores';

  @override
  String get dialog_study_test_download_url_text => 'StudyU 앱을 다운로드';

  @override
  String get dialog_study_test_download_url_outro => '하여 테스트할 수도 있습니다.';

  @override
  String get dialog_study_test_section_notice => '⚠️ 주의 사항';

  @override
  String get dialog_study_test_section_notice_text =>
      '• 연구를 시작하면 모든 테스트 사용자와 해당 데이터가 초기화됩니다.';

  @override
  String get dialog_action_study_test_start => '테스트 시작';

  @override
  String enrolled_count_tooltip(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count명이 이 코드로 연구에 등록되었습니다',
      one: '$count명이 이 코드로 연구에 등록되었습니다',
      zero: '아직 이 코드로 연구에 등록된 사람이 없습니다',
    );
    return '$_temp0';
  }

  @override
  String get form_code_create => '새 초대 코드';

  @override
  String get form_code_readonly => '초대 코드';

  @override
  String get form_field_code => '코드';

  @override
  String get form_field_code_tooltip => '참여자가 연구에 등록할 때 사용할 고유한 코드를 입력하세요.';

  @override
  String get form_field_code_required => '코드를 입력하세요.';

  @override
  String form_field_code_minlength(num minLength) {
    return '코드는 $minLength자 이상이어야 합니다.';
  }

  @override
  String form_field_code_maxlength(num maxLength) {
    return '코드는 $maxLength자 이하여야 합니다.';
  }

  @override
  String get form_field_code_alreadyused => '이미 사용 중인 코드입니다.';

  @override
  String get form_field_is_preconfigured_schedule => '사전 지정 일정';

  @override
  String get form_field_is_preconfigured_schedule_description =>
      '이 초대 코드로 등록하는 참여자에게 적용할 중재 단계와 중재를 미리 지정할 수 있습니다. 이 기능을 켜면 연구 설계의 기본 일정 대신 여기에서 지정한 일정이 적용됩니다.';

  @override
  String get form_field_preconfigured_schedule_type => '일정';

  @override
  String get form_field_preconfigured_schedule_intervention_a => '중재 A';

  @override
  String get form_field_preconfigured_schedule_intervention_b => '중재 B';

  @override
  String get form_field_preconfigured_schedule_intervention_default => '기본 설정';

  @override
  String get form_field_preconfigured_schedule_intervention_hint => '중재 선택…';

  @override
  String get code_list_section_title => '초대 코드';

  @override
  String get code_public_disabled => '공개 모집';

  @override
  String get code_public_disabled_description =>
      '참여자는 아래 링크나 QR 코드 또는 앱의 공개 연구 목록을 통해 이 연구에 참여할 수 있습니다. 초대 코드는 비공개 연구에서만 사용하므로 여기에서는 제공되지 않습니다.';

  @override
  String get code_list_empty_title => '아직 아무도 초대하지 않았습니다.';

  @override
  String get code_list_empty_description => '초대 코드를 통해 연구에 참여자를 추가하세요.';

  @override
  String get code_list_header_code => '코드';

  @override
  String get code_list_header_actions => '관리';

  @override
  String get action_button_code_new => '새 코드';

  @override
  String get participant_details_title => '참여자 상세 정보';

  @override
  String get participant_details_study_days_description =>
      '색상은 연구일별 과제 상태를 나타냅니다. 예정된 모든 시간대의 기록을 마치면 해당 UTC 기준 연구일의 영양 일지가 완료됩니다. 각 날짜에 마우스 포인터를 올리면 해당 날짜의 과제를 볼 수 있습니다.';

  @override
  String get participant_details_color_legend_title => '범례';

  @override
  String get participant_details_color_tooltip_legend_title => '활동 상세 범례';

  @override
  String get participant_details_color_legend_completed_task => '과제 완료';

  @override
  String get participant_details_color_legend_completed_task_tooltip =>
      '참여자가 이 과제를 완료했습니다.';

  @override
  String get participant_details_color_legend_missed_task => '과제 누락';

  @override
  String get participant_details_color_legend_missed_task_tooltip =>
      '참여자가 이 과제를 완료하지 못했습니다.';

  @override
  String get participant_details_color_legend_completed => '모든 과제 완료';

  @override
  String get participant_details_color_legend_partially_completed =>
      '일부 과제 미완료';

  @override
  String get participant_details_color_legend_missed => '모든 과제 누락';

  @override
  String get participant_details_completed_legend_tooltip =>
      '해당 연구일에 예정된 모든 과제를 완료했습니다.';

  @override
  String get participant_details_partially_completed_legend_tooltip =>
      '해당 연구일에 예정된 과제 중 일부를 완료했습니다.';

  @override
  String get participant_details_incomplete_legend_tooltip =>
      '해당 연구일에 예정된 과제를 하나도 완료하지 않았습니다.';

  @override
  String get participant_details_progress_empty_title => '아직 연구 진행 데이터가 없습니다';

  @override
  String get participant_details_progress_empty_description =>
      '참여자가 연구를 시작하면 여기에서 진행 상황을 모니터링할 수 있습니다.';

  @override
  String get monitoring_no_participants_title => '아직 이 연구에 참여자가 없습니다';

  @override
  String get monitoring_no_participants_description =>
      '참여자가 연구에 등록하면 여기에서 진행 현황과 데이터를 확인할 수 있습니다.';

  @override
  String get monitoring_participants_title => '참여자 현황';

  @override
  String get monitoring_total => '전체 참여자 수';

  @override
  String get monitoring_active => '참여 중';

  @override
  String get monitoring_active_tooltip => '현재 연구에 참여 중인 참여자 수';

  @override
  String get monitoring_inactive => '활동 없음';

  @override
  String get monitoring_inactive_tooltip => '3일을 초과하여 연속으로 과제를 완료하지 않은 참여자 수';

  @override
  String get monitoring_dropout => '중도 탈락';

  @override
  String get monitoring_dropout_tooltip =>
      '연구 종료 전에 참여를 중단했거나 5일을 초과하여 연속으로 활동이 없는 참여자 수';

  @override
  String get monitoring_completed => '완료';

  @override
  String get monitoring_completed_tooltip => '연구를 끝까지 완료한 참여자 수';

  @override
  String get monitoring_table_column_participant_id => 'ID';

  @override
  String get monitoring_table_column_invite_code => '초대 코드';

  @override
  String get monitoring_table_column_enrolled => '시작 일시';

  @override
  String get monitoring_table_column_last_activity => '마지막 활동';

  @override
  String get monitoring_table_column_day_in_study => '연구 진행 일수';

  @override
  String get monitoring_table_column_completed_intervention_tasks =>
      '완료한 중재 과제';

  @override
  String get monitoring_table_column_completed_surveys => '완료한 측정';

  @override
  String get monitoring_table_row_tooltip_dropout =>
      '이 참여자는 중도 탈락 상태이며 새 활동은 추가되지 않습니다.';

  @override
  String get monitoring_table_days_in_study_header_tooltip => '참여자가 연구에 참여한 일수';

  @override
  String get monitoring_table_completed_interventions_header_tooltip =>
      '연구 기간의 모든 중재 과제를 완료했습니다.';

  @override
  String get monitoring_table_completed_surveys_header_tooltip =>
      '완료한 설문은 연구일마다 한 번 집계됩니다. 영양 일지에서 기록을 완료한 각 시간대는 배정된 UTC 기준 연구일에 한 번씩 집계됩니다.';

  @override
  String get banner_text_study_recruit_draft =>
      '아직 연구를 시작하지 않아 이 페이지의 링크를 사용할 수 없습니다.';

  @override
  String get banner_text_study_analyze_draft =>
      '아직 연구를 시작하지 않아 이 페이지에는 테스트 중 생성된 데이터가 표시됩니다.\n실제 참여자를 대상으로 연구를 시작하면 이 페이지의 테스트 데이터는 초기화됩니다.';

  @override
  String get action_button_study_export => '데이터 내보내기';

  @override
  String get action_button_study_export_prompt => '직접 데이터를 분석하시겠습니까?';

  @override
  String get study_export_unavailable_empty_tooltip => '아직 사용할 수 있는 데이터가 없습니다';

  @override
  String get study_export_unavailable_no_permission_tooltip =>
      '이 연구의 데이터에 접근할 권한이 없습니다.';

  @override
  String get study_launch_title => '수고하셨습니다! 👏 연구를 시작할 준비가 되셨나요?';

  @override
  String get study_launch_participation_intro => '이 연구는';

  @override
  String get study_launch_participation_outro => '';

  @override
  String get study_launch_post_launch_intro => '연구를 시작한 후:';

  @override
  String get study_launch_post_launch_summary =>
      '- 연구 설계가 잠겨 더 이상 수정할 수 없습니다.\n- 모든 테스트 데이터가 초기화됩니다(테스트 사용자, 과제 및 결과 포함).';

  @override
  String get study_launch_success_title => '연구가 시작되었습니다!';

  @override
  String get study_launch_success_description =>
      '이제 StudyU 앱에서 참여자를 초대하고 등록할 수 있습니다.';

  @override
  String get study_public_launch_success_description =>
      '이제 연구가 StudyU 앱에서 모든 사용자에게 제공됩니다.';

  @override
  String get action_button_post_launch_followup => '참여자 추가';

  @override
  String get action_button_post_launch_followup_skip => '건너뛰기';

  @override
  String get action_button_study_participation_change => '참여 방식 변경';

  @override
  String get form_field_required => '이 항목을 입력하세요.';

  @override
  String get form_invalid_prompt => '필수 항목을 모두 입력해 주세요';

  @override
  String get copy_suffix_label => '복사본';

  @override
  String date_diff_years(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count년 전',
      one: '1년 전',
    );
    return '$_temp0';
  }

  @override
  String date_diff_months(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count개월 전',
      one: '1개월 전',
    );
    return '$_temp0';
  }

  @override
  String date_diff_days(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count일 전',
      one: '1일 전',
    );
    return '$_temp0';
  }

  @override
  String date_diff_hours(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count시간 전',
      one: '1시간 전',
    );
    return '$_temp0';
  }

  @override
  String date_diff_minutes(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count분 전',
      one: '1분 전',
    );
    return '$_temp0';
  }

  @override
  String date_diff_seconds(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count초 전',
      one: '1초 전',
    );
    return '$_temp0';
  }

  @override
  String get date_just_now => '방금';

  @override
  String get action_edit => '편집';

  @override
  String get action_pin => '고정';

  @override
  String get action_unpin => '고정 해제';

  @override
  String get action_delete => '삭제';

  @override
  String get action_delete_code => '코드 삭제';

  @override
  String get action_remove => '제거';

  @override
  String get action_duplicate => '복제';

  @override
  String get action_clipboard => '클립보드에 복사';

  @override
  String get action_copy_invite_code => '초대 코드 복사';

  @override
  String get action_copy_invite_link => '초대 링크 복사';

  @override
  String get action_qr_code_show => 'QR 코드 보기';

  @override
  String get action_qr_code_download => 'QR 코드 다운로드';

  @override
  String get action_share => '초대 링크 공유';

  @override
  String get action_copy_link => '링크 복사';

  @override
  String get action_copy_invitation => '초대장 복사';

  @override
  String get action_reportPrimary => '주요 보고서로 설정';

  @override
  String get action_study_duplicate_draft => '초안으로 복사';

  @override
  String get action_study_export_results => '결과 내보내기';

  @override
  String get action_export_study_definition => '연구 설정 내보내기';

  @override
  String get dialog_continue => '계속';

  @override
  String get dialog_close => '닫기';

  @override
  String get dialog_cancel => '취소';

  @override
  String get dialog_save => '저장';

  @override
  String get sync_initial => '저장할 변경 사항이 없습니다';

  @override
  String get sync_dirty => '저장되지 않은 변경 사항이 있습니다';

  @override
  String get sync_saving => '변경 사항을 저장하는 중…';

  @override
  String get sync_done => '모든 변경 사항이 저장되었습니다.';

  @override
  String get sync_last_saved => '마지막 저장';

  @override
  String get sync_failed => '변경 사항을 저장할 수 없습니다.';

  @override
  String get iconpicker_nonempty_prompt => '아이콘 변경';

  @override
  String get iconpicker_empty_prompt => '아이콘 선택';

  @override
  String get iconpicker_remove_prompt => '아이콘 제거';

  @override
  String get iconpicker_dialog_title => '아이콘 선택';

  @override
  String get dialog_unsaved_changes_title => '저장하지 않은 변경 사항을 버리시겠습니까?';

  @override
  String get dialog_unsaved_changes_description =>
      '지금 나가면 최근 변경 사항이 사라지며 복구할 수 없습니다.';

  @override
  String get dialog_action_unsaved_changes_stay => '계속 편집';

  @override
  String get dialog_action_unsaved_changes_discard => '변경 사항 버리기';

  @override
  String get under_construction => '준비 중';

  @override
  String get under_construction_description =>
      '아직 준비 중인 기능입니다. 잠시 후 다시 확인해 주세요.';

  @override
  String get fitbit_credentials_instruction =>
      'Fitbit 데이터를 연동하려면 다음 절차에 따라 Client ID와 Client Secret을 발급받으세요:';

  @override
  String get fitbit_credentials_step1 =>
      '1. Fitbit Developer Portal(개발자 포털)로 이동하세요.';

  @override
  String get fitbit_credentials_step2 =>
      '2. Fitbit 계정으로 로그인하세요. 계정이 없다면 새로 만드세요.';

  @override
  String get fitbit_credentials_step3 =>
      '3. ‘Manage’(관리)에서 ‘Register an App’(앱 등록)을 선택하세요.';

  @override
  String get fitbit_credentials_step4 =>
      '4. 앱 이름, 설명, Redirect URL 등 필수 항목을 입력하세요. Redirect URL에는 \"studyu://fitbit/auth\"를 사용하세요.';

  @override
  String get fitbit_credentials_step5 =>
      '5. ‘OAuth 2.0 Application Type’에서 ‘Client’를 선택하고, ‘Access’를 ‘Read-Only’로 설정하세요.';

  @override
  String get fitbit_credentials_step6 =>
      '6. 양식을 제출하여 ‘Client ID’와 ‘Client Secret’을 발급받으세요.';

  @override
  String get fitbit_credentials_step7 =>
      '7. 하루 중 상세 데이터(intraday data)에 대한 접근 권한을 요청하려면 다음 양식을 작성하세요. 이 절차를 완료하지 않으면 연구에 사용할 Fitbit 데이터를 가져올 수 없습니다.';

  @override
  String get fitbit_credentials_step8 => '8. 발급받은 인증 정보를 아래 입력란에 복사하여 붙여 넣으세요.';

  @override
  String get fitbit_credentials_screenshot_step1 => '1단계: 개발자 포털';

  @override
  String get fitbit_credentials_screenshot_step2 => '2단계: 로그인';

  @override
  String get fitbit_credentials_screenshot_step3 => '3단계: 앱 등록';

  @override
  String get fitbit_credentials_screenshot_step4 => '4단계: 세부 정보 입력';

  @override
  String get fitbit_credentials_screenshot_step5 => '5단계: 접근 권한 설정';

  @override
  String get fitbit_credentials_screenshot_step6 => '6단계: 인증 정보 발급';

  @override
  String get fitbit_credentials_screenshot_step7 => '7단계: 양식 작성';

  @override
  String get fitbit_only_participant_title => '본인만 참여하는 연구인 경우';

  @override
  String get fitbit_only_participant_subtitle =>
      '연구를 만든 본인이 유일한 참여자라면 하루 중 상세 데이터(intraday data) 요청 양식을 작성하지 않아도 됩니다. 다음 절차를 따르세요:';

  @override
  String get study_import_title => '연구 가져오기';

  @override
  String get study_import_description =>
      'JSON 파일에서 연구 설정을 가져옵니다. 가져온 설정으로 새 초안 연구가 생성됩니다.';

  @override
  String get study_import_button => 'JSON 파일에서 연구 가져오기';

  @override
  String get study_import_success => '연구를 가져왔습니다.';

  @override
  String get fitbit_only_participant_step_1 =>
      'Fitbit 앱을 등록할 때 앱 유형을 ‘Personal’(개인용)로 선택하세요.';

  @override
  String get fitbit_only_participant_step_2 =>
      '데이터를 동기화할 때는 Fitbit 시계와 설정한 Fitbit 앱에 연결된 Google 계정과 동일한 계정을 사용하세요.';

  @override
  String get client_id => '클라이언트 ID';

  @override
  String get client_id_label_help =>
      'Fitbit Developer Portal에서 발급받은 Client ID를 입력하세요.';

  @override
  String get client_id_hint => '클라이언트 ID';

  @override
  String get client_secret => '클라이언트 시크릿';

  @override
  String get client_secret_label_help =>
      'Fitbit Developer Portal에서 발급받은 Client Secret을 입력하세요.';

  @override
  String get client_secret_hint => '클라이언트 시크릿';

  @override
  String get fitbit_credentials_how_to_obtain => 'Fitbit 인증 정보 발급 방법';

  @override
  String get fitbit_client_id_required => '클라이언트 ID를 입력하세요.';

  @override
  String get fitbit_client_secret_required => '클라이언트 시크릿을 입력하세요.';

  @override
  String get fitbit_question_type_required => 'Fitbit 데이터 유형을 하나 이상 선택하세요.';

  @override
  String get screenshots_for_guidance => '안내용 스크린샷:';

  @override
  String get fitbit_question_type_heartrate_description =>
      '하루 동안 매분 측정된 심박수를 기록합니다.';

  @override
  String get fitbit_question_type_steps_description => '매분 측정된 걸음 수를 기록합니다.';

  @override
  String get fitbit_question_type_sleep_description =>
      '수면 중 30초~1분 간격으로 수면 단계(깨어 있음, 얕은 수면, 깊은 수면, REM 수면)를 기록합니다.';

  @override
  String get html_styling_banner_description =>
      '‘서식 지정 가능’으로 표시된 입력란에서는 기본 HTML 태그로 내용을 꾸밀 수 있습니다. 예시는 다음과 같습니다:';

  @override
  String get html_styling_bold_example => '굵게 표시';

  @override
  String get html_styling_bold_code => '<b>굵은 텍스트</b>';

  @override
  String get html_styling_italic_example => '기울임꼴로 표시';

  @override
  String get html_styling_italic_code => '<i>기울임꼴 텍스트</i>';

  @override
  String get html_styling_underline_example => '밑줄 표시';

  @override
  String get html_styling_underline_code => '<u>밑줄이 있는 텍스트</u>';

  @override
  String get html_styling_link_example => '클릭할 수 있는 링크 추가';

  @override
  String get html_styling_link_code =>
      '<a href=\"https://example.com\">링크 텍스트</a>';

  @override
  String get html_styling_linebreak_example => '줄 바꿈 추가';

  @override
  String get html_styling_linebreak_code => '첫 번째 줄<br>두 번째 줄';

  @override
  String get html_styling_more_info => '자세한 내용은 다음 문서를 참고하세요:';

  @override
  String get html_styling_documentation_link => 'HTML 문서';

  @override
  String get study_schedule_learn_more => '연구 일정 설계에 대해 자세히 알아보기';

  @override
  String get study_schedule_banner_explanation =>
      '다음 용어를 사용합니다:\n\n각 연구는 일정한 길이의 중재 단계(중재 기간 또는 중재 블록)로 구성됩니다. 예를 들어 각 7일인 단계가 네 개라면 총 연구 기간은 28일입니다. 연구 시작 전에 기초 관찰 기간을 추가할 수도 있습니다. 기초 관찰 기간은 각 중재 단계와 동일한 길이로 고정됩니다. 따라서 7일씩 네 단계에 기초 관찰 기간을 추가하면 총 35일이 됩니다.\n\n중재 단계의 순서는 여러 방식으로 설정할 수 있습니다. 두 중재 A와 B를 교대, 순서 균형, 무작위 또는 사용자 지정 방식으로 배치합니다.\n\n교대·순서 균형·무작위 방식에서는 두 중재 단계를 한 쌍으로 묶어 한 주기로 정의합니다. 무작위 방식은 교대 또는 순서 균형 형태의 순서를 생성합니다.\n한 주기의 예: AB(교대), AB(순서 균형), AB/BA(무작위).\n두 주기의 예: ABAB(교대), ABBA(순서 균형), ABAB/ABBA(무작위).\n\n사용자 지정 방식에서는 ABBAA와 같이 원하는 순서를 설정할 수 있습니다. 이때 한 주기는 지정한 순서 전체를 뜻합니다. 예를 들어 ABBAA를 두 주기 반복하면 ABBAAABBAA가 됩니다.';

  @override
  String get study_schedule_banner_description =>
      '중재 순서의 유형과 각 유형이 연구 결과에 미치는 영향을 이해하고, 효과적인 N-of-1 연구를 설계하세요.';

  @override
  String get study_schedule_alternating_description =>
      '교대: 각 참여자가 ABAB 순서에 따라 중재를 번갈아 적용합니다. 중재가 바뀌는 순서를 예측할 수 있습니다.';

  @override
  String get study_schedule_balanced_description =>
      '순서 균형: 각 참여자가 ABBA 순서에 따라 중재를 적용합니다. 중재가 바뀌는 순서를 예측할 수 있습니다.';

  @override
  String get study_schedule_random_description =>
      '무작위: 각 주기의 중재 순서를 완전히 무작위로 정하여 가능한 한 다양한 순서가 나오도록 합니다.';

  @override
  String get study_schedule_custom_description =>
      '사용자 지정: 연구의 요구 사항에 맞게 중재 순서를 직접 설정하세요.';

  @override
  String get form_measurement_type_select => 'Add measurements';

  @override
  String get form_measurement_type_survey => 'Create custom survey';

  @override
  String get form_measurement_type_survey_description =>
      'Build a survey using questions and scales.';

  @override
  String get form_measurement_type_template => 'Measurement library';

  @override
  String get form_measurement_category_all => 'All';

  @override
  String get form_measurement_category_all_heading => 'All measurements';

  @override
  String get form_measurement_category_nutrition => 'Nutrition';

  @override
  String get form_measurement_category_nutrition_heading =>
      'Nutrition measurements';

  @override
  String get form_measurement_search_placeholder => 'Search measurements';

  @override
  String get form_survey_template_empty =>
      'No predefined measurements available';

  @override
  String get form_survey_template_added => 'Added';

  @override
  String get form_survey_template_added_to_study => 'Added to study';

  @override
  String get form_survey_template_apply => 'Add';

  @override
  String form_survey_template_add_selected_count(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $count measurements',
      one: 'Add 1 measurement',
      zero: 'Add measurements',
    );
    return '$_temp0';
  }

  @override
  String get form_survey_template_adding => 'Adding…';

  @override
  String form_survey_template_all_days(int count) {
    return 'All $count days';
  }

  @override
  String get form_survey_template_select_every_survey =>
      'Select every survey in this measurement';

  @override
  String get form_survey_template_expand_days => 'Show survey days';

  @override
  String get form_survey_template_collapse_days => 'Hide survey days';

  @override
  String get form_survey_template_choose_day => 'Choose day';

  @override
  String get form_survey_template_add_and_edit => 'Add and edit';

  @override
  String get form_survey_template_single_help => '1 editable survey';

  @override
  String form_survey_template_multi_day_help(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count surveys · Scheduled daily',
      one: '1 survey · Scheduled daily',
    );
    return '$_temp0';
  }

  @override
  String form_survey_template_day_label(int day) {
    return 'Day $day';
  }

  @override
  String get form_survey_schedule_title => 'Occurrence schedule';

  @override
  String get form_survey_schedule_active => 'One occurrence pattern is active';

  @override
  String get form_survey_schedule_inactive =>
      '설문 일정이 꺼져 있으면 연구 기간 동안 매일 설문이 표시됩니다.';

  @override
  String get form_survey_schedule_separation_help =>
      'Occurrence controls which study days show the survey.';

  @override
  String get form_survey_schedule_pattern_help =>
      'Choose one pattern. Selecting another pattern replaces the current one.';

  @override
  String get form_survey_schedule_specific_days => 'Specific days';

  @override
  String get form_survey_schedule_every_n_days => 'Every N days';

  @override
  String get form_survey_schedule_per_cycle => 'Per cycle';

  @override
  String get form_survey_schedule_select_days => 'Select study days:';

  @override
  String form_survey_schedule_day_label(int day) {
    return 'Day $day';
  }

  @override
  String get form_survey_schedule_every_n_interval_label => 'Every';

  @override
  String get form_survey_schedule_days_suffix => 'days';

  @override
  String get form_survey_schedule_every_n_delay_label =>
      'Delay first occurrence by';

  @override
  String get form_survey_schedule_every_n_delay_suffix =>
      'days after the first study day';

  @override
  String form_survey_schedule_every_n_delay_help(int totalDays) {
    return 'With no delay, the first occurrence is on the first study day. The study has $totalDays days.';
  }

  @override
  String get form_survey_schedule_per_cycle_delay_label =>
      'Delay each cycle occurrence by';

  @override
  String get form_survey_schedule_per_cycle_delay_suffix =>
      'days after the cycle\'s first day';

  @override
  String form_survey_schedule_per_cycle_help(
    int cycleLengthDays,
    int phasesPerCycle,
    int phaseDuration,
  ) {
    return 'Each cycle is $cycleLengthDays days ($phasesPerCycle phases × $phaseDuration days).';
  }

  @override
  String get form_survey_schedule_target_cycles =>
      'Target cycles (leave empty for all):';

  @override
  String form_survey_schedule_cycle_label(int cycle) {
    return 'Cycle $cycle';
  }

  @override
  String get form_survey_schedule_include_baseline => 'Include baseline phase';

  @override
  String get form_survey_schedule_summary_title => 'Schedule summary';

  @override
  String get form_survey_schedule_summary_empty => 'No matching days';

  @override
  String form_survey_schedule_summary_days(String days) {
    return 'Appears on: $days';
  }

  @override
  String form_survey_schedule_summary_occurrences(int count, int totalDays) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count occurrences across $totalDays study days',
      one: '$count occurrence across $totalDays study days',
    );
    return '$_temp0';
  }

  @override
  String get form_measurement_type_nutrition => 'Nutrition tracking';

  @override
  String get form_measurement_type_nutrition_description =>
      'Track food and drink intake with a structured journal or photos.';

  @override
  String get form_field_nutrition_instructions => 'Instructions';

  @override
  String get form_field_nutrition_instructions_hint =>
      'Enter instructions for the participant';

  @override
  String get form_field_nutrition_collect_meal_context =>
      'Collect meal context';

  @override
  String get form_field_nutrition_collect_meal_context_help =>
      'Ask participants where and with whom they ate.';

  @override
  String get form_field_nutrition_allow_meals =>
      'Allow saved meals in meal logs';

  @override
  String get form_field_nutrition_allow_meals_help =>
      'Participants can add saved meals alongside individual foods while logging. When creating a new saved meal from a log, existing saved meals are expanded into their food ingredients.';

  @override
  String get form_field_nutrition_minimum_meals_required => 'Daily meal target';

  @override
  String get form_field_nutrition_minimum_meals_help =>
      'Suggested number of non-skipped meals per day. Participants can save their log and leave the task below this target.';

  @override
  String get form_field_nutrition_minimum_meals_hint => 'Optional';

  @override
  String get form_field_nutrition_default_title => 'Nutrition tracking';

  @override
  String get form_field_nutrition_custom_meal_types => 'Custom Meal Types';

  @override
  String get form_field_nutrition_custom_meal_types_hint =>
      'Leave empty to use defaults';

  @override
  String get form_field_nutrition_add_meal_type => 'Add meal type';

  @override
  String form_field_nutrition_meal_type_label(Object index) {
    return 'Meal type $index';
  }

  @override
  String get form_field_nutrition_minimum_meals_min_error =>
      'Must be at least 1';

  @override
  String get filter_studies => '연구 필터';

  @override
  String get filter_manage_presets => '필터 사전 설정 관리';

  @override
  String get filter_load_preset => '필터 사전 설정 불러오기';

  @override
  String get filter_save_changes => '변경 사항 저장';

  @override
  String get filter_save_as_new => '새 사전 설정으로 저장';

  @override
  String get filter_delete_preset => '필터 사전 설정 삭제';

  @override
  String get filter_reset_all => '모두 지우기';

  @override
  String get filter_dialog_save_title => '필터 사전 설정 저장';

  @override
  String get filter_dialog_preset_name_hint => '사전 설정 이름';

  @override
  String get filter_category_basic => '기본 정보';

  @override
  String get filter_category_visibility => '공개 범위 및 역할';

  @override
  String get filter_category_participants => '참여자';

  @override
  String get filter_category_dates => '날짜';

  @override
  String get filter_field_title => '제목';

  @override
  String get filter_field_status => '상태';

  @override
  String get filter_field_participation => '참여 방식';

  @override
  String get filter_field_result_sharing => '결과 공유';

  @override
  String get filter_field_registry_published => '연구 등록부 게시 여부';

  @override
  String get filter_field_participant_count => '참여자 수';

  @override
  String get filter_field_active_count => '참여 중인 인원';

  @override
  String get filter_field_completed_count => '완료 인원';

  @override
  String get filter_field_created_date => '생성일';

  @override
  String get filter_date_from => '시작일';

  @override
  String get filter_date_to => '종료일';

  @override
  String get filter_operator_contains => '포함';

  @override
  String get filter_operator_equals => '일치';

  @override
  String get filter_operator_starts_with => '~로 시작';

  @override
  String get filter_operator_ends_with => '~로 끝남';

  @override
  String get filter_operator_is => '같음';

  @override
  String get filter_operator_is_not => '같지 않음';

  @override
  String get filter_operator_min => '최소';

  @override
  String get filter_operator_max => '최대';

  @override
  String get filter_operator_exactly => '정확히';

  @override
  String get filter_operator_more_than => '초과';

  @override
  String get filter_operator_less_than => '미만';

  @override
  String get filter_bool_yes => '예';

  @override
  String get filter_bool_no => '아니요';

  @override
  String get preset_my_active_studies => '진행 중인 내 연구';

  @override
  String get preset_studies_needing_attention => '확인이 필요한 연구';

  @override
  String get preset_recently_created => '최근 생성된 연구';

  @override
  String get preset_public_studies => '공개 연구';

  @override
  String get preset_draft_studies => '초안 연구';

  @override
  String get preset_custom => '사용자 지정 사전 설정';

  @override
  String get preset_none => '사용자 지정 사전 설정 없음';

  @override
  String get preset_tooltip_my_active_studies => '본인이 소유한 연구 중 현재 진행 중인 연구';

  @override
  String get preset_tooltip_studies_needing_attention => '참여율이 낮은 진행 중인 연구';

  @override
  String get preset_tooltip_recently_created => '지난 30일 동안 생성된 연구';

  @override
  String get preset_tooltip_public_studies => '연구 등록부에 게시되었거나 결과가 공개된 연구';

  @override
  String get preset_tooltip_draft_studies => '현재 초안 상태인 연구';

  @override
  String get preset_loaded_tooltip => '현재 적용 중인 사전 설정';

  @override
  String get filter_result_sharing_public => '공개';

  @override
  String get filter_result_sharing_private => '비공개';

  @override
  String get filter_result_sharing_organization => '기관';

  @override
  String get participation_open => '공개';

  @override
  String get participation_invite => '초대 전용';

  @override
  String get filter_section_default_presets => '기본 사전 설정';

  @override
  String get filter_section_custom_presets => '사용자 지정 사전 설정';

  @override
  String get filter_button_advanced => '필터 설정…';

  @override
  String get filter_button_clear => '필터 해제';

  @override
  String get filter_button_main => '필터';

  @override
  String get code_list_no_results_title => '조건에 맞는 초대 코드가 없습니다';

  @override
  String get code_list_no_results_description => '더 많은 초대 코드를 보려면 검색어를 변경하세요.';

  @override
  String get code_list_search_hint => '초대 코드 검색';

  @override
  String get code_list_search_hint_compact => '코드 검색';

  @override
  String code_list_total_count(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '초대 $count건',
      one: '초대 1건',
    );
    return '$_temp0';
  }

  @override
  String get code_list_rows_per_page => '페이지당 행 수:';

  @override
  String code_list_page_range(int start, int end, int count) {
    return '$count개 중 $start–$end';
  }

  @override
  String get code_list_page_fetch_error =>
      '다음 페이지를 불러올 수 없습니다. 인터넷 연결을 확인한 후 다시 시도해 주세요.';

  @override
  String get code_list_retry => '다시 시도';

  @override
  String get action_regenerate_invite_code => '초대 코드 재생성';

  @override
  String get dialog_qr_code_description =>
      '참여자가 연구에 접속할 수 있도록 링크나 QR 코드를 공유하세요. 참여자가 휴대전화에서 링크를 열거나 QR 코드를 스캔하면 StudyU 앱이 열리고 연구에 등록됩니다.';

  @override
  String get studies_filter_add_filter => '필터 추가';

  @override
  String get studies_filter_remove_filter => '필터 제거';

  @override
  String get studies_end_of_list_create => '연구를 만드세요.';

  @override
  String get studies_end_of_list_public => '원하는 연구를 찾지 못했나요?';

  @override
  String get error_qr_code_generation => 'QR 코드를 표시할 수 없습니다.';

  @override
  String get form_field_invite_link => '초대 링크';

  @override
  String get form_field_invite_link_tooltip =>
      '참여자가 StudyU 앱을 열고 연구에 참여할 수 있도록 이 링크를 공유하세요.';

  @override
  String get form_field_invitation_message => '초대 메시지';

  @override
  String invitation_message_intro(Object title) {
    return 'StudyU를 통해 “$title” 연구에 참여하도록 초대받으셨습니다.';
  }

  @override
  String get invitation_message_install_app =>
      '1. 필요한 경우 휴대전화에 StudyU Health 앱을 설치하세요:';

  @override
  String invitation_message_android(Object link) {
    return 'Android: $link';
  }

  @override
  String invitation_message_ios(Object link) {
    return 'iPhone/iPad: $link';
  }

  @override
  String get invitation_message_open_link => '2. 휴대전화에서 다음 초대 링크를 여세요:';

  @override
  String get invitation_message_alternative =>
      '또는 StudyU Health 앱을 열고 다음 초대 코드를 입력하세요:';

  @override
  String get form_field_report_improvementDirection_hint => '개선 방향을 선택하세요';

  @override
  String get form_field_report_data_source_hint => '데이터 소스를 선택하세요';

  @override
  String get form_field_report_data_source_empty => '설정된 척도형 설문 문항이 없습니다';

  @override
  String get form_field_nutrition_track_water => '물 섭취량 기록';

  @override
  String get form_field_nutrition_track_water_help =>
      '참여자가 매일 마신 물의 양을 기록할 수 있습니다.';

  @override
  String get form_survey_template_days_outside_study =>
      '일부 날짜가 연구 기간을 벗어납니다. 선택할 수 있는 날짜를 개별적으로 선택하세요.';

  @override
  String get form_survey_template_day_outside_study => '연구 기간 외';

  @override
  String get form_field_nutrition_completion_window_error =>
      '각 영양 기록 시간대의 시작 시간은 종료 시간보다 빠르거나 같아야 합니다.';

  @override
  String get form_field_nutrition_show_statistics => '영양 통계 표시';

  @override
  String get form_field_nutrition_show_statistics_help =>
      '참가자에게 하루 영양 섭취량 합계와 변화 추이를 보여 줍니다. 이 정보는 참가자가 무엇을 먹거나 기록하는지에 영향을 주어 이후 기록에 편향을 일으킬 수 있습니다.';

  @override
  String get blind_interventions => '중재 눈가림';

  @override
  String get blind_interventions_label => '각 단계가 시작될 때 해당 중재를 공개합니다.';

  @override
  String get blind_interventions_tooltip =>
      '앱에서 향후 중재 배정을 숨깁니다. 연구 데이터에는 전체 일정이 포함됩니다. 참여자가 반복되는 순서를 추측할 수 있습니다.';
}
