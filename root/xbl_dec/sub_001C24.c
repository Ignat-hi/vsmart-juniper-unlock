__int64 sub_1C24()
{
  __int64 (__fastcall *v0)(void *, _QWORD, _UNKNOWN **); // x9
  __int64 v1; // x19
  __int64 v2; // x0
  int v4; // [xsp+0h] [xbp-30h]
  __int64 v5; // [xsp+10h] [xbp-20h] BYREF
  int v6; // [xsp+1Ch] [xbp-14h] BYREF

  v0 = *((__int64 (__fastcall **)(void *, _QWORD, _UNKNOWN **))off_E2D0 + 40);
  v6 = 0;
  v5 = 4;
  v1 = v0(&unk_E0E8, 0, &off_E218);
  if ( v1 != 0 )
  {
    sub_5214(0x80000000LL, "VB: Reset_State: Cannot locate gQcomQseecomProtocolGuid!\n");
  }
  else
  {
    if ( dword_E1F4 == 0 )
    {
      if ( (*(__int64 (__fastcall **)(const __int16 *, void *, _QWORD, __int64 *, int *))(qword_E2F8 + 72))(
             L"keymaster",
             &unk_E038,
             0,
             &v5,
             &v6) != 0 )
      {
        v1 = (*((__int64 (__fastcall **)(void *, const char *, int *))off_E218 + 1))(off_E218, "keymaster", &v6);
        if ( v1 != 0 )
        {
          sub_5214(0x80000000LL, "VB: Reset_State: QseecomStartApp failed! status= %d\n", v1);
          return v1;
        }
      }
      dword_E1F4 = v6;
    }
    v2 = (*((__int64 (**)(void))off_E218 + 3))();
    if ( v2 != 0 || v4 != 0 )
    {
      sub_5214(0x80000000LL, "VB: Reset_State: QseecomSendCmd failed! status: %d rsp: %d\n", v2, v4);
      return 80;
    }
    else
    {
      return 0;
    }
  }
  return v1;
}
