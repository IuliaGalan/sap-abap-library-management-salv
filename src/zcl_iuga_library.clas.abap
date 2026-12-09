CLASS zcl_iuga_library DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES ty_role TYPE c LENGTH 1.
    TYPES ty_t_books TYPE STANDARD TABLE OF ziuga_lib_book WITH DEFAULT KEY.
    CONSTANTS: BEGIN OF gc_role,
                 student TYPE ty_role VALUE 'S',
                 admin   TYPE ty_role VALUE 'A',
               END OF gc_role.

    METHODS constructor IMPORTING iv_role TYPE ty_role.
    METHODS read_books.
    METHODS display.
    METHODS validate_book
      IMPORTING is_book         TYPE ziuga_lib_book
      RETURNING VALUE(rv_error) TYPE string.
    METHODS save_books
      IMPORTING it_books     TYPE ty_t_books
      RETURNING VALUE(rv_ok) TYPE abap_bool.
    METHODS delete_books
      IMPORTING it_books     TYPE ty_t_books
      RETURNING VALUE(rv_ok) TYPE abap_bool.
    METHODS show_editable_grid
      IMPORTING iv_container TYPE c.
    CLASS-METHODS RUN IMPORTING IV_ROLE TYPE TY_ROLE.

  PRIVATE SECTION.
    DATA mv_role  TYPE ty_role.
    DATA mt_books TYPE STANDARD TABLE OF ziuga_lib_book WITH DEFAULT KEY.
    DATA mo_alv   TYPE REF TO cl_salv_table.
    DATA mt_books_db TYPE ty_t_books.
    DATA mo_container TYPE REF TO cl_gui_custom_container.
    DATA mo_grid      TYPE REF TO cl_gui_alv_grid.

    METHODS build_fieldcat
      RETURNING VALUE(rt_fcat) TYPE lvc_t_fcat.

    METHODS adjust_columns.
    METHODS prepare_alv.

ENDCLASS.



CLASS ZCL_IUGA_LIBRARY IMPLEMENTATION.


  METHOD adjust_columns.
    DATA(lo_cols) = mo_alv->get_columns( ).
    TRY.
        lo_cols->get_column( 'MANDT' )->set_visible( abap_false ).

        DATA(lo_col) = lo_cols->get_column( 'TITLE' ).
        lo_col->set_short_text( 'Title' ).
        lo_col->set_medium_text( 'Title' ).
        lo_col->set_long_text( 'Title' ).

        lo_col = lo_cols->get_column( 'AUTHOR' ).
        lo_col->set_short_text( 'Author' ).
        lo_col->set_medium_text( 'Author' ).
        lo_col->set_long_text( 'Author' ).

        IF mv_role = gc_role-student.
          lo_cols->get_column( 'TOTAL_QUANTITY' )->set_visible( abap_false ).
          lo_cols->get_column( 'LOCATION' )->set_visible( abap_false ).
        ENDIF.
      CATCH cx_salv_not_found.
    ENDTRY.
  ENDMETHOD.


  METHOD constructor.
    mv_role = iv_role.
  ENDMETHOD.


  METHOD display.
    prepare_alv( ).
    mo_alv->display( ).
  ENDMETHOD.


  METHOD read_books.
    SELECT * FROM ziuga_lib_book
      ORDER BY isbn
      INTO TABLE @mt_books.
      mt_books_db = mt_books.
  ENDMETHOD.


  METHOD RUN.
    DATA(LO_LIB) = NEW ZCL_IUGA_LIBRARY( IV_ROLE ).
    LO_LIB->READ_BOOKS( ).
    LO_LIB->DISPLAY( ).
  ENDMETHOD.


  METHOD prepare_alv.
    TRY.
        cl_salv_table=>factory(
          IMPORTING r_salv_table = mo_alv
          CHANGING  t_table      = mt_books ).

        mo_alv->get_functions( )->set_all( abap_true ).
        mo_alv->get_columns( )->set_optimize( abap_true ).
        mo_alv->get_display_settings( )->set_striped_pattern( abap_true ).

        adjust_columns( ).
      CATCH cx_salv_msg INTO DATA(lx_msg).
        MESSAGE lx_msg TYPE 'E'.
    ENDTRY.
  ENDMETHOD.


  METHOD save_books.
    DATA lt_seen TYPE SORTED TABLE OF ziuga_lib_book-isbn WITH UNIQUE KEY table_line.

    rv_ok = abap_false.

    " Validate everything first: all-or-nothing save
    LOOP AT it_books INTO DATA(ls_book).
      DATA(lv_error) = validate_book( ls_book ).
      IF lv_error IS NOT INITIAL.
        MESSAGE lv_error TYPE 'S' DISPLAY LIKE 'E'.
        RETURN.
      ENDIF.

      INSERT ls_book-isbn INTO TABLE lt_seen.
      IF sy-subrc <> 0.
        MESSAGE |ISBN { ls_book-isbn } appears more than once.| TYPE 'S' DISPLAY LIKE 'E'.
        RETURN.
      ENDIF.

      " A new row must not overwrite an existing book
      IF NOT line_exists( mt_books_db[ isbn = ls_book-isbn ] ).
        SELECT SINGLE isbn FROM ziuga_lib_book
          WHERE isbn = @ls_book-isbn
          INTO @DATA(lv_isbn).
        IF sy-subrc = 0.
          MESSAGE |ISBN { ls_book-isbn } already exists.| TYPE 'S' DISPLAY LIKE 'E'.
          RETURN.
        ENDIF.
      ENDIF.
    ENDLOOP.

    MODIFY ziuga_lib_book FROM TABLE @it_books.
    IF sy-subrc = 0.
      COMMIT WORK.
      mt_books_db = it_books.
      rv_ok = abap_true.
      MESSAGE 'Changes saved successfully.' TYPE 'S'.
    ELSE.
      ROLLBACK WORK.
      MESSAGE 'Saving failed.' TYPE 'S' DISPLAY LIKE 'E'.
    ENDIF.
  ENDMETHOD.


  METHOD validate_book.
    DATA(lv_name) = COND string( WHEN is_book-title IS NOT INITIAL
                                 THEN is_book-title
                                 ELSE is_book-isbn ).

    IF strlen( is_book-isbn ) <> 13 OR is_book-isbn CN '0123456789'.
      rv_error = |{ lv_name }: ISBN must contain exactly 13 digits.|.
      RETURN.
    ENDIF.
    IF is_book-title IS INITIAL.
      rv_error = |ISBN { is_book-isbn }: title is required.|.
      RETURN.
    ENDIF.
    IF is_book-total_quantity < 0.
      rv_error = |{ lv_name }: total quantity cannot be negative.|.
      RETURN.
    ENDIF.
    IF is_book-available_quantity < 0.
      rv_error = |{ lv_name }: available quantity cannot be negative.|.
      RETURN.
    ENDIF.
    IF is_book-available_quantity > is_book-total_quantity.
      rv_error = |{ lv_name }: available quantity cannot exceed total quantity.|.
    ENDIF.
  ENDMETHOD.


  METHOD delete_books.
    DATA lt_to_delete TYPE ty_t_books.
    DATA lv_answer    TYPE c LENGTH 1.

    rv_ok = abap_false.

    IF it_books IS INITIAL.
      MESSAGE 'Select at least one book to delete.' TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    DATA(lv_text) = COND string(
      WHEN lines( it_books ) = 1
      THEN |Delete the book "{ it_books[ 1 ]-title }"?|
      ELSE |Delete the { lines( it_books ) } selected books?| ).

    CALL FUNCTION 'POPUP_TO_CONFIRM'
      EXPORTING
        titlebar              = 'Confirm deletion'
        text_question         = lv_text
        text_button_1         = 'Delete'
        text_button_2         = 'Cancel'
        default_button        = '2'
        display_cancel_button = abap_false
      IMPORTING
        answer                = lv_answer
      EXCEPTIONS
        text_not_found        = 1
        OTHERS                = 2.

    IF sy-subrc <> 0 OR lv_answer <> '1'.
      RETURN.    " user cancelled
    ENDIF.

    " Only rows that exist in the database need a DELETE
    LOOP AT it_books INTO DATA(ls_book).
      IF line_exists( mt_books_db[ isbn = ls_book-isbn ] ).
        APPEND ls_book TO lt_to_delete.
      ENDIF.
    ENDLOOP.

    IF lt_to_delete IS NOT INITIAL.
      DELETE ziuga_lib_book FROM TABLE @lt_to_delete.
      IF sy-subrc <> 0.
        ROLLBACK WORK.
        MESSAGE 'Deleting failed.' TYPE 'S' DISPLAY LIKE 'E'.
        RETURN.
      ENDIF.
      COMMIT WORK.

      LOOP AT lt_to_delete INTO ls_book.
        DELETE mt_books_db WHERE isbn = ls_book-isbn.
      ENDLOOP.
    ENDIF.

    rv_ok = abap_true.
    MESSAGE 'Book(s) deleted successfully.' TYPE 'S'.
  ENDMETHOD.


    METHOD build_fieldcat.
    CALL FUNCTION 'LVC_FIELDCATALOG_MERGE'
      EXPORTING
        i_structure_name = 'ZIUGA_LIB_BOOK'
      CHANGING
        ct_fieldcat      = rt_fcat
      EXCEPTIONS
        OTHERS           = 1.

    LOOP AT rt_fcat ASSIGNING FIELD-SYMBOL(<ls_fcat>).
      DATA(lv_text) = SWITCH string( <ls_fcat>-fieldname
        WHEN 'ISBN'               THEN 'ISBN'
        WHEN 'TITLE'              THEN 'Title'
        WHEN 'AUTHOR'             THEN 'Author'
        WHEN 'CATEGORY'           THEN 'Category'
        WHEN 'PUBLICATION_YEAR'   THEN 'Publication Year'
        WHEN 'TOTAL_QUANTITY'     THEN 'Total Quantity'
        WHEN 'AVAILABLE_QUANTITY' THEN 'Available Quantity'
        WHEN 'LOCATION'           THEN 'Location'
        ELSE '' ).

      IF lv_text IS NOT INITIAL.
        <ls_fcat>-coltext   = lv_text.
        <ls_fcat>-scrtext_s = lv_text.
        <ls_fcat>-scrtext_m = lv_text.
        <ls_fcat>-scrtext_l = lv_text.
      ENDIF.

      IF <ls_fcat>-fieldname = 'MANDT'.
        <ls_fcat>-no_out = abap_true.
      ENDIF.

      " Editable: everything except ISBN (key) and Available Quantity (derived)
      <ls_fcat>-edit = xsdbool(
           <ls_fcat>-fieldname = 'TITLE'
        OR <ls_fcat>-fieldname = 'AUTHOR'
        OR <ls_fcat>-fieldname = 'CATEGORY'
        OR <ls_fcat>-fieldname = 'PUBLICATION_YEAR'
        OR <ls_fcat>-fieldname = 'TOTAL_QUANTITY'
        OR <ls_fcat>-fieldname = 'LOCATION' ).
    ENDLOOP.
  ENDMETHOD.


  METHOD show_editable_grid.
    IF mo_grid IS BOUND.
      RETURN.                      " created only once
    ENDIF.

    mo_container = NEW cl_gui_custom_container( container_name = iv_container ).
    mo_grid      = NEW cl_gui_alv_grid( i_parent = mo_container ).

    DATA(ls_layout) = VALUE lvc_s_layo( zebra      = abap_true
                                        cwidth_opt = abap_true
                                        sel_mode   = 'A' ).
    DATA(lt_fcat) = build_fieldcat( ).

    mo_grid->set_table_for_first_display(
      EXPORTING is_layout       = ls_layout
      CHANGING  it_outtab       = mt_books
                it_fieldcatalog = lt_fcat ).

    mo_grid->register_edit_event( i_event_id = cl_gui_alv_grid=>mc_evt_modified ).
  ENDMETHOD.
ENDCLASS.
