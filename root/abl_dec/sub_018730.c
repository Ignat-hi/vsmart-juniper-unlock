__int64 __fastcall sub_18730(__int64 a1)
{
  __int64 *v1; // x0
  __int64 v2; // x21
  __int64 *v3; // x19
  __int64 v4; // x20
  __int64 v5; // x22
  __int64 v6; // x0
  __int64 v7; // x20
  __int64 v9; // x0

  v1 = (__int64 *)sub_1370(a1);
  v2 = *v1;
  v3 = v1;
  v4 = *v1 - 16;
  *v1 = v4;
  v5 = qword_571A8;
  *(_QWORD *)(v2 - 8) = qword_571A8;
  v6 = sub_1E64();
  if ( (_BYTE)v6 != 0 && (_DWORD)(v6 = sub_1E5C()) != 3 )
  {
    v9 = (*((__int64 (__fastcall **)(__int64 *, _QWORD, __int64))off_6B330 + 40))(qword_55FC0, 0, v4);
    if ( v9 != 0 )
    {
      v7 = v9;
      v6 = sub_286C4(v9);
      if ( (_BYTE)v6 != 0 )
      {
        v6 = sub_286F0(0x80000000LL);
        if ( (_BYTE)v6 != 0 )
          v6 = sub_2824C(0x80000000LL, "Unable to locate VB protocol: %r\n", v7);
      }
    }
    else
    {
      v6 = (*(__int64 (**)(void))(*(_QWORD *)(v2 - 16) + 48LL))();
      v7 = v6;
      if ( v6 != 0 )
      {
        v6 = sub_286C4(v6);
        if ( (_BYTE)v6 != 0 )
        {
          v6 = sub_286F0(0x80000000LL);
          if ( (_BYTE)v6 != 0 )
            v6 = sub_2824C(0x80000000LL, "Error Reseting device state: %r\n", v7);
        }
      }
    }
  }
  else
  {
    v7 = 0;
  }
  if ( v5 != *(_QWORD *)(v2 - 8) )
  {
    sub_D774(v6);
    __udf(0);
  }
  *v3 = v2;
  return v7;
}
