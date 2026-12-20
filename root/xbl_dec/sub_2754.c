__int64 __fastcall sub_2754(__int64 a1, __int64 a2, __int64 a3, __int64 a4)
{
  __int64 v4; // x19

  if ( dword_E158 != 2 )
  {
    sub_5214(0x80000000LL, "VB: GetCertFingerPrint: only can be called after image verification for YELLOW state!\n");
    return 80;
  }
  if ( a2 == 0 || a3 == 0 || a4 == 0 )
  {
    sub_5214(0x80000000LL, "VB: GetCertFingerPrint: invalid input parameters!\n");
    return 80;
  }
  v4 = sub_3480(qword_E268, qword_E270, a2, a3, a4);
  if ( v4 != 0 )
    sub_5214(0x80000000LL, "VB: GetCertFingerPrint: cannot get finger print!\n");
  return v4;
}
