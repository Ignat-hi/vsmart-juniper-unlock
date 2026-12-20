__int64 __fastcall sub_37AAC(__int64 a1)
{
  unsigned __int64 v1; // x20
  _QWORD *v2; // x0
  __int64 v3; // x24
  _QWORD *v4; // x19
  __int64 v5; // x25
  __int64 v6; // x0
  __int64 v7; // x0
  __int64 v8; // x0
  __int64 v9; // x0
  __int64 v10; // x8
  __int64 v11; // x8
  __int64 v12; // x8
  __int64 (__fastcall *v13)(__int64 *); // x10
  __int64 v14; // x0
  __int64 v15; // x0
  __int64 v16; // x0
  __int64 v17; // x0
  __int64 v18; // x0
  __int64 v19; // x0
  __int64 v20; // x0

  v2 = (_QWORD *)sub_1370(a1);
  v3 = *v2;
  v4 = v2;
  *v2 -= 96LL;
  v5 = qword_571A8;
  *(_QWORD *)(v3 - 8) = qword_571A8;
  if ( (unsigned __int8)sub_286C4(v2) != 0 && (unsigned __int8)sub_286F0(64) != 0 )
    sub_2824C(64, "Fastboot Build Info: %a %a\n", COERCE_DOUBLE("Dec  8 2020"), COERCE_DOUBLE("18:32:48"));
  sub_1B7D8(0);
  *(_DWORD *)(v3 - 16) = 992624270;
  *(_DWORD *)(v3 - 12) = -1043956334;
  *(_DWORD *)(v3 - 20) = 1330201784;
  *(_DWORD *)(v3 - 28) = 906842971;
  *(_DWORD *)(v3 - 24) = -640037304;
  *(_DWORD *)(v3 - 36) = 1313143949;
  *(_DWORD *)(v3 - 32) = -1633912692;
  *(_DWORD *)(v3 - 40) = 470613966;
  if ( ((*((__int64 (__fastcall **)(__int64, __int64, void *, _QWORD, __int64, __int64))off_6B330 + 46))(
          512,
          8,
          &locret_37F0C,
          0,
          v3 - 40,
          v3 - 88)
      & 0x8000000000000000uLL) == 0 )
  {
    (*((void (__fastcall **)(_QWORD))off_6B330 + 13))(*(_QWORD *)(v3 - 88));
    (*((void (__fastcall **)(_QWORD))off_6B330 + 14))(*(_QWORD *)(v3 - 88));
    v6 = (*((__int64 (__fastcall **)(__int64, _QWORD, _UNKNOWN **))off_6B330 + 40))(v3 - 24, 0, &off_6B370);
    if ( v6 != 0 )
    {
      v7 = sub_37F28(v6);
      if ( (_BYTE)v7 != 0 )
      {
        v7 = sub_37F10();
        if ( (_BYTE)v7 != 0 )
          v7 = sub_2824C(0x80000000LL, "couldnt find USB device protocol, exiting now");
      }
    }
    else
    {
      v8 = sub_39AC8(0);
      if ( v8 != 0 )
      {
        v7 = sub_37F28(v8);
        if ( (_BYTE)v7 != 0 )
        {
          v7 = sub_37F10();
          if ( (_BYTE)v7 != 0 )
            v7 = sub_2824C(0x80000000LL, "couldnt init fastboot , exiting");
        }
      }
      else
      {
        v1 = v3 - 80;
        sub_37F38(v3 - 56, v3 - 72, v3 - 64, v3 - 80);
        *(_QWORD *)(v3 - 48) = 4;
        if ( ((*((__int64 (__fastcall **)(const __int16 *, __int64 *, _QWORD, __int64, __int64))off_6B338 + 9))(
                L"UsbfnMaxSpeed",
                qword_55DD0,
                0,
                v3 - 48,
                v3 - 92)
            & 0x8000000000000000uLL) == 0
          && *(_DWORD *)(v3 - 92) == 5 )
        {
          v10 = *(_QWORD *)(v3 - 64);
          *(_BYTE *)(v10 + 3) = 3;
          *(_BYTE *)(v10 + 2) = 16;
        }
        v11 = *(_QWORD *)(v3 - 56);
        qword_6B390 = v3 - 72;
        qword_6B388 = v11;
        v12 = *(_QWORD *)(v3 - 64);
        byte_6B3B8 = 5;
        qword_6B3C0 = (__int64)&off_5BD88;
        v13 = *((__int64 (__fastcall **)(__int64 *))off_6B370 + 9);
        qword_6B398 = v12;
        qword_6B3A0 = v3 - 80;
        qword_6B3A8 = (__int64)&unk_5BD78;
        qword_6B3B0 = (__int64)qword_51ED8;
        v14 = v13(&qword_6B388);
        if ( v14 < 0 )
        {
          v7 = sub_286C4(v14);
          v1 = 0x8000000000000013uLL;
          if ( (_BYTE)v7 != 0 )
          {
            v7 = sub_37F10();
            if ( (_BYTE)v7 != 0 )
            {
              v7 = sub_37F20();
              v1 = 0x8000000000000013uLL;
              goto LABEL_18;
            }
          }
        }
        else if ( (*((__int64 (__fastcall **)(__int64, __int64 *))off_6B370 + 4))(0x100000, &qword_6B378) < 0 )
        {
          v1 = 9;
          v7 = sub_37F18();
          if ( (_BYTE)v7 != 0 )
          {
            v7 = sub_37F10();
            if ( (_BYTE)v7 != 0 )
              v7 = sub_2824C(0x80000000LL, "Error Allocate RX buffer, cannot enter fastboot mode\n");
          }
        }
        else
        {
          v15 = (*((__int64 (__fastcall **)(__int64, __int64 *))off_6B370 + 4))(0x100000, &qword_6B380);
          v7 = sub_37F28(v15);
          if ( (v1 & 0x8000000000000000uLL) != 0 )
          {
            v1 = 0x8000000000000009uLL;
            if ( (_BYTE)v7 != 0 )
            {
              v7 = sub_37F10();
              if ( (_BYTE)v7 != 0 )
                v7 = sub_2824C(0x80000000LL, "Error Allocate TX buffer, cannot enter fastboot mode\n");
            }
          }
          else if ( (_BYTE)v7 != 0 )
          {
            v7 = sub_286F0(64);
            if ( (_BYTE)v7 != 0 )
              v7 = sub_2824C(64, "Fastboot: Processing commands\n");
          }
        }
      }
    }
LABEL_17:
    if ( v1 != 0 )
      goto LABEL_18;
    goto LABEL_33;
  }
  v7 = ((__int64 (*)(void))sub_37F28)();
  if ( (_BYTE)v7 == 0 )
    goto LABEL_17;
  v7 = sub_37F10();
  if ( (_BYTE)v7 == 0 )
    goto LABEL_17;
  v7 = sub_2824C(0x80000000LL, "Usb controller init event not signaled: %r\n", v1);
  if ( v1 != 0 )
  {
LABEL_18:
    v9 = sub_286C4(v7);
    if ( (_BYTE)v9 == 0 )
      goto LABEL_48;
    v9 = sub_37F10();
    if ( (_BYTE)v9 == 0 )
      goto LABEL_48;
    goto LABEL_46;
  }
LABEL_33:
  v16 = sub_1D5C8(v7);
  v1 = 0x8000000000000015uLL;
  do
  {
    v17 = sub_37808(v16);
    if ( v17 < 0 && v17 != 0x8000000000000015uLL )
    {
      v18 = sub_286C4(v17);
      if ( (_BYTE)v18 != 0 )
      {
        v18 = sub_37F10();
        if ( (_BYTE)v18 != 0 )
          goto LABEL_42;
      }
      goto LABEL_43;
    }
    v16 = sub_399A4(v17);
  }
  while ( (_BYTE)v16 == 0 );
  v18 = sub_286C4(v16);
  if ( (_BYTE)v18 != 0 )
  {
    v18 = sub_37F10();
    if ( (_BYTE)v18 != 0 )
LABEL_42:
      v18 = sub_37F20();
  }
LABEL_43:
  v19 = sub_399B0(v18);
  if ( v19 != 0 )
  {
    v9 = sub_37F28(v19);
    if ( (_BYTE)v9 == 0 )
      goto LABEL_48;
    v9 = sub_37F10();
    if ( (_BYTE)v9 == 0 )
      goto LABEL_48;
LABEL_46:
    v9 = sub_37F20();
    goto LABEL_48;
  }
  v20 = sub_1C9D8();
  v9 = sub_37774(v20);
  v1 = v9;
LABEL_48:
  if ( v5 != *(_QWORD *)(v3 - 8) )
    return sub_D774(v9);
  *v4 = v3;
  return v1;
}
