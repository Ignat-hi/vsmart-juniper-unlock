__int64 __fastcall sub_395D0(__int64 a1, __int64 a2)
{
  _QWORD *v2; // x19
  unsigned __int64 v3; // x22
  __int64 v5; // x23
  __int64 v6; // x8
  __int64 v7; // x24
  __int64 v8; // x0
  __int64 v9; // x26
  __int64 v10; // x0
  __int64 v11; // x0
  char v12; // cf
  __int64 *v13; // x0
  __int64 *v14; // x22
  __int64 result; // x0
  const char *v16; // x0
  __int64 v17; // x0
  __int64 v18; // x0
  double v19; // x2
  __int64 v20; // x0
  __int64 v21; // x0
  __int64 v22; // x0
  __int64 v23; // x0
  __int64 v24; // x0
  __int64 v25; // x0
  __int64 v26; // x0
  __int64 v27; // x0
  __int64 v28; // x0
  __int64 *v29; // x21
  __int64 v30; // x0

  v5 = *(_QWORD *)sub_3E890();
  *(_QWORD *)sub_3E7F0() = v5 - 96;
  v7 = *(_QWORD *)(v6 + 424);
  *(_DWORD *)(v5 - 84) = 0;
  *(_QWORD *)(v5 - 8) = v7;
  v8 = sub_40B90(v5 - 72);
  if ( a2 == 0 )
  {
    v16 = "Invalid input command";
    goto LABEL_52;
  }
  if ( v3 >= 0x40 )
    v9 = 64;
  else
    v9 = v3;
  *(_BYTE *)(a2 + v9) = 0;
  v10 = sub_286C4(v8);
  if ( (_BYTE)v10 != 0 )
  {
    v10 = sub_3E79C();
    if ( (_BYTE)v10 != 0 )
      v10 = sub_2824C(64, "Handling Cmd: %a\n", *(double *)&a2);
  }
  sub_3EA7C(v10);
  v11 = sub_3E84C();
  if ( v12 )
    sub_3E6F0(v11);
  if ( sub_3E9A0(a2, "download") == 0 )
    goto LABEL_19;
  sub_3AF94();
  if ( byte_72416 != 1 )
    goto LABEL_19;
  *(_QWORD *)(v5 - 80) = 0;
  v13 = (__int64 *)sub_1D14(16);
  if ( v13 == nullptr )
    goto LABEL_19;
  *v13 = v9;
  v13[1] = a2;
  v14 = v13;
  if ( (*((__int64 (__fastcall **)(__int64, __int64, __int64 (__fastcall *)(), __int64 *, __int64))off_6B330 + 10))(
         2147484160LL,
         8,
         sub_3B054,
         v13,
         v5 - 80) < 0
    || (result = sub_3E94C(*(_QWORD *)(v5 - 80), 2, 100000)) < 0 )
  {
    sub_1D3C(v14);
    goto LABEL_19;
  }
  if ( result != 0 )
  {
LABEL_19:
    if ( qword_72478 != 0 )
    {
      v17 = sub_41640(v5 - 72, 64, "%a : %r", "Error: Last flash failed");
      v18 = sub_286C4(v17);
      if ( (_BYTE)v18 != 0 )
      {
        v18 = sub_3E56C();
        if ( (_BYTE)v18 != 0 )
          v18 = sub_3E5B4(0x80000000LL, "%a\n", v19);
      }
      sub_3EA70(v18);
      v20 = sub_3E67C();
      if ( v12 )
        sub_3E6F0(v20);
      v21 = sub_3E9A0(a2, "flash");
      if ( v21 == 0 )
        goto LABEL_38;
      sub_3EA7C(v21);
      v22 = sub_3E84C();
      if ( v12 )
        sub_3E6F0(v22);
      if ( sub_3E9A0(a2, "download") == 0 )
      {
LABEL_38:
        result = sub_38224(v5 - 72);
        qword_72478 = 0;
        goto LABEL_53;
      }
    }
    if ( byte_72417 == 1 )
    {
      sub_2A398("erase");
      v23 = sub_3E67C();
      if ( v12 )
        sub_3E6F0(v23);
      v24 = sub_3E97C();
      if ( v24 == 0 )
        goto LABEL_36;
      sub_3EA70(v24);
      v25 = sub_3E67C();
      if ( v12 )
        sub_3E6F0(v25);
      if ( sub_3E97C() == 0 )
      {
LABEL_36:
        v26 = sub_18F10(v5 - 84);
        if ( (_BYTE)v26 != 0 )
        {
          byte_72417 = 0;
          goto LABEL_43;
        }
        if ( (unsigned __int8)sub_286C4(v26) != 0 && (unsigned __int8)sub_3E6E8() != 0 )
          sub_3E8FC();
        v16 = "Warning: battery's capacity is very low\n";
LABEL_52:
        result = sub_38224(v16);
        goto LABEL_53;
      }
    }
    else
    {
      v27 = sub_2A398("getvar:partition-type");
      if ( (unsigned __int64)(v27 + 1) >= 0x17 )
        sub_3E6F0(v27);
      if ( sub_3E97C() == 0 )
        byte_72417 = 1;
    }
LABEL_43:
    if ( (unsigned int)sub_3B0A0(a2, 0) != 0
      || (unsigned __int8)sub_228A8() == 0 && (unsigned int)sub_3B0A0(a2, 1u) != 0
      || (_DWORD)(v28 = sub_3B0A0(a2, 2u)) != 0 )
    {
      v16 = "permission denied, auth needed.";
    }
    else
    {
      v29 = &qword_72460;
      while ( 1 )
      {
        v29 = (__int64 *)*v29;
        if ( v29 == nullptr )
          break;
        v28 = sub_2A56C(a2, v29[1], *((unsigned int *)v29 + 4));
        if ( v28 == 0 )
        {
          result = ((__int64 (__fastcall *)(__int64, __int64, _QWORD))v29[3])(
                     a2 + *((unsigned int *)v29 + 4),
                     qword_72448,
                     (unsigned int)qword_72430);
          goto LABEL_53;
        }
      }
      if ( (unsigned __int8)sub_286C4(v28) != 0 && (unsigned __int8)sub_3E56C() != 0 )
        sub_3E584();
      v16 = "unknown command";
    }
    goto LABEL_52;
  }
LABEL_53:
  if ( v7 == *(_QWORD *)(v5 - 8) )
  {
    *v2 = v5;
  }
  else
  {
    v30 = sub_D774(result);
    return sub_399A4(v30);
  }
  return result;
}
