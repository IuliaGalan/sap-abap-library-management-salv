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
    METHODS confirm_exit
      RETURNING VALUE(rv_leave) TYPE abap_bool.
    METHODS borrow_book
      IMPORTING iv_isbn      TYPE ziuga_lib_book-isbn
      RETURNING VALUE(rv_ok) TYPE abap_bool.
    METHODS return_book
      IMPORTING iv_isbn      TYPE ziuga_lib_book-isbn
      RETURNING VALUE(rv_ok) TYPE abap_bool.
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

    METHODS handle_toolbar
      FOR EVENT toolbar OF cl_gui_alv_grid
      IMPORTING e_object e_interactive.
    METHODS handle_user_command
      FOR EVENT user_command OF cl_gui_alv_grid
      IMPORTING e_ucomm.

    METHODS add_book.
    METHODS delete_selected.
    METHODS save_changes.
    METHODS refresh_grid.
    METHODS has_unsaved_changes
      RETURNING VALUE(rv_changed) TYPE abap_bool.
    METHODS apply_quantity_rules
      RETURNING VALUE(rv_ok) TYPE abap_bool.

    METHODS adjust_columns.
    METHODS prepare_alv.

    TYPES: BEGIN OF ty_book_display.
        INCLUDE TYPE ziuga_lib_book.
    TYPES:   color TYPE lvc_t_scol,
           END OF ty_book_display.
    TYPES ty_t_display TYPE STANDARD TABLE OF ty_book_display WITH DEFAULT KEY.

    DATA mt_display TYPE ty_t_display.

    METHODS build_display.

    METHODS on_double_click
      FOR EVENT double_click OF cl_salv_events_table
      IMPORTING row column.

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
        build_display( ).                                     " NOU

        cl_salv_table=>factory(
          IMPORTING r_salv_table = mo_alv
          CHANGING  t_table      = mt_display ).              " era mt_books

        mo_alv->get_functions( )->set_all( abap_true ).

        IF mv_role = gc_role-student.                         " NOU
          SET HANDLER on_double_click FOR mo_alv->get_event( ).
        ENDIF.

        mo_alv->get_columns( )->set_optimize( abap_true ).
        mo_alv->get_display_settings( )->set_striped_pattern( abap_true ).

        adjust_columns( ).

        mo_alv->get_columns( )->set_color_column( 'COLOR' ).  " NOU
      CATCH cx_salv_error INTO DATA(lx_error).                " era cx_salv_msg
        MESSAGE lx_error->get_text( ) TYPE 'E'.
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

    SET HANDLER handle_toolbar      FOR mo_grid.
    SET HANDLER handle_user_command FOR mo_grid.

    DATA(ls_layout) = VALUE lvc_s_layo( zebra      = abap_true
                                        cwidth_opt = abap_true
                                        sel_mode   = 'A' ).
    DATA(lt_fcat) = build_fieldcat( ).

    " Hide the standard row-editing buttons: we use our own
    DATA(lt_excluded) = VALUE ui_functions(
      ( cl_gui_alv_grid=>mc_fc_loc_append_row )
      ( cl_gui_alv_grid=>mc_fc_loc_insert_row )
      ( cl_gui_alv_grid=>mc_fc_loc_delete_row )
      ( cl_gui_alv_grid=>mc_fc_loc_copy_row )
      ( cl_gui_alv_grid=>mc_fc_loc_copy )
      ( cl_gui_alv_grid=>mc_fc_loc_cut )
      ( cl_gui_alv_grid=>mc_fc_loc_paste )
      ( cl_gui_alv_grid=>mc_fc_loc_paste_new_row )
      ( cl_gui_alv_grid=>mc_fc_loc_undo ) ).

    mo_grid->set_table_for_first_display(
      EXPORTING is_layout           = ls_layout
                it_toolbar_excluding = lt_excluded
      CHANGING  it_outtab           = mt_books
                it_fieldcatalog     = lt_fcat ).

    mo_grid->register_edit_event( i_event_id = cl_gui_alv_grid=>mc_evt_modified ).
  ENDMETHOD.


  METHOD add_book.
    DATA lt_fields TYPE STANDARD TABLE OF sval.
    DATA lv_rc     TYPE c LENGTH 1.

    mo_grid->check_changed_data( ).

    lt_fields = VALUE #( ( tabname   = 'ZIUGA_LIB_BOOK'
                           fieldname = 'ISBN'
                           field_obl = abap_true ) ).

    CALL FUNCTION 'POPUP_GET_VALUES'
      EXPORTING
        popup_title     = 'New book - enter ISBN'
      IMPORTING
        returncode      = lv_rc
      TABLES
        fields          = lt_fields
      EXCEPTIONS
        error_in_fields = 1
        OTHERS          = 2.

    IF sy-subrc <> 0 OR lv_rc = 'A'.
      RETURN.                      " cancelled
    ENDIF.

    DATA(lv_isbn) = CONV ziuga_lib_book-isbn( lt_fields[ 1 ]-value ).

    IF strlen( lv_isbn ) <> 13 OR lv_isbn CN '0123456789'.
      MESSAGE 'ISBN must contain exactly 13 digits.' TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    IF line_exists( mt_books[ isbn = lv_isbn ] ).
      MESSAGE |ISBN { lv_isbn } already exists.| TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    SELECT SINGLE isbn FROM ziuga_lib_book
      WHERE isbn = @lv_isbn
      INTO @DATA(lv_dummy).
    IF sy-subrc = 0.
      MESSAGE |ISBN { lv_isbn } already exists.| TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    APPEND VALUE #( isbn = lv_isbn ) TO mt_books.
    refresh_grid( ).
    MESSAGE 'New row added. Fill in the details, then press Save.' TYPE 'S'.
  ENDMETHOD.


  METHOD apply_quantity_rules.
    rv_ok = abap_false.

    LOOP AT mt_books ASSIGNING FIELD-SYMBOL(<ls_book>).
      READ TABLE mt_books_db INTO DATA(ls_old)
           WITH KEY isbn = <ls_book>-isbn.
      IF sy-subrc <> 0.
        " new book: all copies are available
        <ls_book>-available_quantity = <ls_book>-total_quantity.
      ELSEIF <ls_book>-total_quantity <> ls_old-total_quantity.
        DATA(lv_new_avail) = ls_old-available_quantity
                           + ( <ls_book>-total_quantity - ls_old-total_quantity ).
        IF lv_new_avail < 0.
          MESSAGE |{ <ls_book>-title }: total quantity cannot be lower than the number of borrowed copies.|
                  TYPE 'S' DISPLAY LIKE 'E'.
          RETURN.
        ENDIF.
        <ls_book>-available_quantity = lv_new_avail.
      ENDIF.
    ENDLOOP.

    rv_ok = abap_true.
  ENDMETHOD.


  METHOD confirm_exit.
    DATA lv_answer TYPE c LENGTH 1.

    rv_leave = abap_true.

    IF mo_grid IS NOT BOUND.
      RETURN.
    ENDIF.

    mo_grid->check_changed_data( ).

    IF has_unsaved_changes( ) = abap_false.
      RETURN.
    ENDIF.

    CALL FUNCTION 'POPUP_TO_CONFIRM'
      EXPORTING
        titlebar              = 'Unsaved changes'
        text_question         = 'You have unsaved changes. Leave without saving?'
        text_button_1         = 'Leave'
        text_button_2         = 'Stay'
        default_button        = '2'
        display_cancel_button = abap_false
      IMPORTING
        answer                = lv_answer
      EXCEPTIONS
        text_not_found        = 1
        OTHERS                = 2.

    rv_leave = xsdbool( sy-subrc = 0 AND lv_answer = '1' ).
  ENDMETHOD.


  METHOD delete_selected.
    DATA lt_sel TYPE ty_t_books.

    mo_grid->check_changed_data( ).
    mo_grid->get_selected_rows( IMPORTING et_index_rows = DATA(lt_rows) ).

    LOOP AT lt_rows INTO DATA(ls_row).
      READ TABLE mt_books INTO DATA(ls_book) INDEX ls_row-index.
      IF sy-subrc = 0.
        APPEND ls_book TO lt_sel.
      ENDIF.
    ENDLOOP.

    IF delete_books( lt_sel ) = abap_true.
      LOOP AT lt_sel INTO ls_book.
        DELETE mt_books WHERE isbn = ls_book-isbn.
      ENDLOOP.
      refresh_grid( ).
    ENDIF.
  ENDMETHOD.


  METHOD handle_toolbar.
    DATA ls_button TYPE stb_button.

    ls_button-butn_type = 3.   " separator
    APPEND ls_button TO e_object->mt_toolbar.

    ls_button = VALUE #( function  = 'ADD_BOOK'
                         icon      = icon_insert_row
                         quickinfo = 'Create a new book'
                         text      = 'Create' ).
    APPEND ls_button TO e_object->mt_toolbar.

    ls_button = VALUE #( function  = 'DELETE_BOOK'
                         icon      = icon_delete_row
                         quickinfo = 'Delete selected books'
                         text      = 'Delete' ).
    APPEND ls_button TO e_object->mt_toolbar.

    ls_button = VALUE #( function  = 'SAVE_BOOKS'
                         icon      = icon_system_save
                         quickinfo = 'Save changes'
                         text      = 'Save' ).
    APPEND ls_button TO e_object->mt_toolbar.
  ENDMETHOD.


  METHOD handle_user_command.
    CASE e_ucomm.
      WHEN 'ADD_BOOK'.
        add_book( ).
      WHEN 'DELETE_BOOK'.
        delete_selected( ).
      WHEN 'SAVE_BOOKS'.
        save_changes( ).
    ENDCASE.
  ENDMETHOD.


  METHOD has_unsaved_changes.
    DATA(lt_current) = mt_books.
    DATA(lt_saved)   = mt_books_db.

    SORT lt_current BY isbn.
    SORT lt_saved   BY isbn.

    rv_changed = xsdbool( lt_current <> lt_saved ).
  ENDMETHOD.


  METHOD refresh_grid.
    mo_grid->refresh_table_display(
      is_stable = VALUE #( row = abap_true col = abap_true ) ).
  ENDMETHOD.


  METHOD save_changes.
    mo_grid->check_changed_data( ).

    IF apply_quantity_rules( ) = abap_false.
      RETURN.
    ENDIF.

    IF save_books( mt_books ) = abap_true.
      SORT mt_books BY isbn.
    ENDIF.
    refresh_grid( ).
  ENDMETHOD.


  METHOD borrow_book.
    DATA ls_loan TYPE ziuga_lib_loan.

    rv_ok = abap_false.

    SELECT SINGLE title, available_quantity
      FROM ziuga_lib_book
      WHERE isbn = @iv_isbn
      INTO @DATA(ls_book).
    IF sy-subrc <> 0.
      MESSAGE 'Book not found.' TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    " One active loan per student and book
    SELECT SINGLE loan_id FROM ziuga_lib_loan
      WHERE student_id = @sy-uname
        AND isbn       = @iv_isbn
        AND status     = 'B'
      INTO @DATA(lv_existing).
    IF sy-subrc = 0.
      MESSAGE |You have already borrowed "{ ls_book-title }".|
              TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    IF ls_book-available_quantity <= 0.
      MESSAGE |"{ ls_book-title }" is not available: all copies are borrowed.|
              TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    TRY.
        ls_loan-loan_id = cl_system_uuid=>create_uuid_c32_static( ).
      CATCH cx_uuid_error.
        MESSAGE 'Could not create the loan record.' TYPE 'S' DISPLAY LIKE 'E'.
        RETURN.
    ENDTRY.

    " Atomic decrease: only succeeds while at least one copy is left
    UPDATE ziuga_lib_book
      SET available_quantity = available_quantity - 1
      WHERE isbn = @iv_isbn
        AND available_quantity > 0.
    IF sy-subrc <> 0.
      ROLLBACK WORK.
      MESSAGE |"{ ls_book-title }" is not available: all copies are borrowed.|
              TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    ls_loan-student_id  = sy-uname.
    ls_loan-isbn        = iv_isbn.
    ls_loan-borrow_date = sy-datum.
    ls_loan-status      = 'B'.

    INSERT ziuga_lib_loan FROM @ls_loan.
    IF sy-subrc <> 0.
      ROLLBACK WORK.
      MESSAGE 'Borrowing failed.' TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    COMMIT WORK.
    rv_ok = abap_true.
    MESSAGE |You borrowed "{ ls_book-title }". Copies left: { ls_book-available_quantity - 1 }.|
            TYPE 'S'.
  ENDMETHOD.


    METHOD return_book.
    rv_ok = abap_false.

    SELECT SINGLE title, total_quantity
      FROM ziuga_lib_book
      WHERE isbn = @iv_isbn
      INTO @DATA(ls_book).
    IF sy-subrc <> 0.
      MESSAGE 'Book not found.' TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    " Only a book that this student has borrowed can be returned
    SELECT SINGLE loan_id FROM ziuga_lib_loan
      WHERE student_id = @sy-uname
        AND isbn       = @iv_isbn
        AND status     = 'B'
      INTO @DATA(lv_loan_id).
    IF sy-subrc <> 0.
      MESSAGE |You have not borrowed "{ ls_book-title }", so there is nothing to return.|
              TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    " Increase by 1, but never above the total quantity
    UPDATE ziuga_lib_book
      SET available_quantity = available_quantity + 1
      WHERE isbn = @iv_isbn
        AND available_quantity < @ls_book-total_quantity.
    IF sy-subrc <> 0.
      ROLLBACK WORK.
      MESSAGE |Cannot return "{ ls_book-title }": all copies are already in the library.|
              TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    UPDATE ziuga_lib_loan
      SET status      = 'R',
          return_date = @sy-datum
      WHERE loan_id = @lv_loan_id.
    IF sy-subrc <> 0.
      ROLLBACK WORK.
      MESSAGE 'Returning failed.' TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    COMMIT WORK.
    rv_ok = abap_true.
    MESSAGE |You returned "{ ls_book-title }".| TYPE 'S'.
  ENDMETHOD.


  METHOD build_display.
    DATA ls_row TYPE ty_book_display.
    DATA ls_col TYPE lvc_s_scol.

    CLEAR mt_display.
    LOOP AT mt_books INTO DATA(ls_book).
      CLEAR: ls_row, ls_col.
      MOVE-CORRESPONDING ls_book TO ls_row.

      ls_col-fname     = 'AVAILABLE_QUANTITY'.
      ls_col-color-int = 0.
      ls_col-color-inv = 0.
      IF ls_book-available_quantity >= 10.
        ls_col-color-col = 5.   " green
      ELSEIF ls_book-available_quantity >= 1.
        ls_col-color-col = 3.   " yellow
      ELSE.
        ls_col-color-col = 6.   " red
      ENDIF.

      APPEND ls_col TO ls_row-color.
      APPEND ls_row TO mt_display.
    ENDLOOP.
  ENDMETHOD.


  METHOD on_double_click.
    DATA lv_answer TYPE c LENGTH 1.
    DATA lv_done   TYPE abap_bool.

    READ TABLE mt_books INTO DATA(ls_book) INDEX row.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.

    CALL FUNCTION 'POPUP_TO_CONFIRM'
      EXPORTING
        titlebar              = 'Borrow or return'
        text_question         = |{ ls_book-title }: what do you want to do?|
        text_button_1         = 'Borrow'
        text_button_2         = 'Return'
        default_button        = '1'
        display_cancel_button = abap_true
      IMPORTING
        answer                = lv_answer
      EXCEPTIONS
        OTHERS                = 1.

    CASE lv_answer.
      WHEN '1'.
        lv_done = borrow_book( ls_book-isbn ).
      WHEN '2'.
        lv_done = return_book( ls_book-isbn ).
      WHEN OTHERS.
        RETURN.
    ENDCASE.

 " Always redraw, so colours stay correct after success and after errors
    read_books( ).
    build_display( ).
    TRY.
        mo_alv->get_columns( )->set_color_column( 'COLOR' ).
      CATCH cx_salv_data_error.
        " ignored
    ENDTRY.
    mo_alv->refresh( refresh_mode = if_salv_c_refresh=>full ).

  ENDMETHOD.
ENDCLASS.
