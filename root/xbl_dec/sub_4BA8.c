unsigned __int64 __fastcall sub_4BA8(__int64 a1, unsigned __int64 a2, __int64 a3, unsigned __int64 a4)
{
  unsigned __int64 v4; // x19

  v4 = a4;
  if ( a2 >= a4 )
  {
    sub_3F30(a1, a3, a4);
  }
  else
  {
    sub_3F30(a1, a3, a2);
    return a2;
  }
  return v4;
}
