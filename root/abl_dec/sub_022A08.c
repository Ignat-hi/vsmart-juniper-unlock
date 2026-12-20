unsigned __int64 __fastcall sub_22A08(__int64 a1, char a2)
{
  int v3; // w22
  _QWORD *v4; // x0
  __int64 v5; // x24
  _QWORD *v6; // x19
  _DWORD *v7; // x11
  _DWORD *v8; // x12
  __int64 v9; // x25
  __int64 v10; // x0
  unsigned __int64 v11; // x20
  __int64 v12; // x0
  __int64 v13; // x0
  int v14; // w8
  __int64 v15; // x21
  unsigned __int64 v16; // x0
  unsigned __int64 v17; // x23
  __int64 v18; // x21

  v3 = a1;
  v4 = (_QWORD *)sub_1370(a1);
  v5 = *v4;
  v6 = v4;
  v7 = (_DWORD *)(*v4 - 1100LL);
  v8 = (_DWORD *)(*v4 - 1104LL);
  *v4 -= 1120LL;
  v9 = qword_571A8;
  *(_QWORD *)(v5 - 8) = qword_571A8;
  *v7 = -1591535077;
  *v8 = -1637314660;
  *(_DWORD *)(v5 - 1108) = 1248343420;
  *(_DWORD *)(v5 - 1112) = -2102605537;
  if ( v3 != 1 )
  {
    if ( v3 != 0 )
    {
      v11 = 0x8000000000000003uLL;
      goto LABEL_35;
    }
    if ( byte_6A985 != a2 )
    {
      byte_6A985 = a2;
      v10 = sub_17E98(1);
      if ( v10 != 0 )
      {
        v11 = v10;
        v4 = (_QWORD *)sub_286C4(v10);
        if ( (_BYTE)v4 != 0 )
        {
          v4 = (_QWORD *)sub_286F0(0x80000000LL);
          if ( (_BYTE)v4 != 0 )
            v4 = (_QWORD *)sub_2824C(0x80000000LL, "Unable set the unlock value: %r\n", v11);
        }
        goto LABEL_35;
      }
    }
LABEL_13:
    v13 = sub_18730();
    if ( v13 != 0 )
    {
      v11 = v13;
      v14 = a2 == 0;
      if ( v3 != 0 )
      {
        if ( (unsigned __int8)byte_6A986 != v14 )
        {
          byte_6A986 = a2 == 0;
          v13 = sub_17E98(1);
          if ( v13 != 0 )
          {
            v15 = v13;
            v13 = sub_286C4(v13);
            if ( (_BYTE)v13 != 0 )
            {
              v13 = sub_286F0(0x80000000LL);
              if ( (_BYTE)v13 != 0 )
                v13 = sub_2824C(0x80000000LL, "Unable set the unlock critical value: %r\n", v15);
            }
          }
        }
      }
      else if ( (unsigned __int8)byte_6A985 != v14 )
      {
        byte_6A985 = a2 == 0;
        v13 = sub_17E98(1);
        if ( v13 != 0 )
        {
          v18 = v13;
          v13 = sub_286C4(v13);
          if ( (_BYTE)v13 != 0 )
          {
            v13 = sub_286F0(0x80000000LL);
            if ( (_BYTE)v13 != 0 )
              v13 = sub_2824C(0x80000000LL, "Unable set the unlock value: %r\n", v18);
          }
        }
      }
      v4 = (_QWORD *)sub_286C4(v13);
      if ( (_BYTE)v4 != 0 )
      {
        v4 = (_QWORD *)sub_286F0(0x80000000LL);
        if ( (_BYTE)v4 != 0 )
          v4 = (_QWORD *)sub_2824C(0x80000000LL, "Unable to set the Value: %r", v11);
      }
      goto LABEL_35;
    }
    (*((void (__fastcall **)(__int64, __int64, _QWORD))off_6B330 + 45))(v5 - 1096, 1088, 0);
    v16 = sub_2A398("recovery\n--wipe_data\n--reason=MasterClearConfirm\n--locale=en_US\n");
    v17 = v16;
    if ( v16 + 1 >= 0x42 )
    {
      sub_2AB8C("AsciiStrLen", 1412);
      if ( v17 < 0x42 )
        goto LABEL_23;
    }
    else if ( v16 < 0x42 )
    {
LABEL_23:
      v4 = (_QWORD *)sub_291CC(
                       v5 - 1032,
                       1024,
                       "recovery\n--wipe_data\n--reason=MasterClearConfirm\n--locale=en_US\n",
                       v17);
      v11 = (unsigned __int64)v4;
      if ( v4 == nullptr )
      {
        if ( (unsigned int)sub_E2E8(0) != 2
          || (v4 = (_QWORD *)sub_17FA8(v5 - 1112), v11 = (unsigned __int64)v4, v4 == nullptr) )
        {
          v4 = (_QWORD *)((__int64 (__fastcall *)(__int64, __int64, __int64))loc_184A0)(v5 - 1112, v5 - 1096, 1088);
          v11 = (unsigned __int64)v4;
        }
      }
      goto LABEL_35;
    }
    sub_2AB8C("AsciiStrnCpyS", 558);
    goto LABEL_23;
  }
  if ( byte_6A986 == a2 )
    goto LABEL_13;
  byte_6A986 = a2;
  v12 = sub_17E98(1);
  if ( v12 == 0 )
    goto LABEL_13;
  v11 = v12;
  v4 = (_QWORD *)sub_286C4(v12);
  if ( (_BYTE)v4 != 0 )
  {
    v4 = (_QWORD *)sub_286F0(0x80000000LL);
    if ( (_BYTE)v4 != 0 )
      v4 = (_QWORD *)sub_2824C(0x80000000LL, "Unable set the unlock critical value: %r\n", v11);
  }
LABEL_35:
  if ( v9 != *(_QWORD *)(v5 - 8) )
  {
    sub_D774(v4);
    __udf(0);
  }
  *v6 = v5;
  return v11;
}
